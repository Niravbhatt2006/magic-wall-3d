package com.magicwall3d.app

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import androidx.exifinterface.media.ExifInterface
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import kotlinx.coroutines.suspendCancellableCoroutine
import java.io.File
import java.io.FileOutputStream
import java.nio.FloatBuffer
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.max
import kotlin.math.min

data class NeuralDepthOutput(
    val normalizedImagePath: String,
    val cutoutPath: String,
    val depthMapPath: String,
    val depthEngineUsed: String,
    val imageWidth: Int,
    val imageHeight: Int,
    val left: Double,
    val top: Double,
    val right: Double,
    val bottom: Double,
    val labels: List<String>,
    val hasSubject: Boolean
)

class NeuralDepthEngine(private val context: Context) {

    private val segmenter by lazy {
        val options = SubjectSegmenterOptions.Builder()
            .enableForegroundConfidenceMask()
            .enableForegroundBitmap()
            .build()
        SubjectSegmentation.getClient(options)
    }

    private val labeler by lazy {
        ImageLabeling.getClient(
            ImageLabelerOptions.Builder()
                .setConfidenceThreshold(0.55f)
                .build()
        )
    }

    /**
     * Decodes image safely, applies EXIF rotation/flip so portrait photos are NEVER sideways,
     * and caps max dimension to 2160px for crisp QHD+ rendering without OOM.
     */
    private fun decodeUprightBitmap(imagePath: String): Bitmap {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(imagePath, opts)
        val maxSide = max(opts.outWidth, opts.outHeight)
        var sampleSize = 1
        while (maxSide / sampleSize > 2800) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val raw = BitmapFactory.decodeFile(imagePath, decodeOpts)
            ?: throw IllegalArgumentException("Failed to decode image at $imagePath")

        val matrix = Matrix()
        try {
            val exif = ExifInterface(imagePath)
            when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.postRotate(90f)
                    matrix.postScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.postRotate(270f)
                    matrix.postScale(-1f, 1f)
                }
            }
        } catch (_: Exception) {
        }

        val rotated = if (!matrix.isIdentity) {
            val r = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
            if (r != raw) raw.recycle()
            r
        } else {
            raw
        }

        // Cap long edge to 2160px for super-fast, crisp S23 Ultra QHD+ display
        val longEdge = max(rotated.width, rotated.height)
        return if (longEdge > 2160) {
            val ratio = 2160f / longEdge.toFloat()
            val nw = (rotated.width * ratio).toInt().coerceAtLeast(1)
            val nh = (rotated.height * ratio).toInt().coerceAtLeast(1)
            val scaled = Bitmap.createScaledBitmap(rotated, nw, nh, true)
            if (scaled != rotated) rotated.recycle()
            scaled
        } else {
            rotated
        }
    }

    suspend fun processImage(imagePath: String): NeuralDepthOutput {
        // 1. Decode EXIF-normalized upright bitmap FIRST so bg, cutout, and depth map match 1:1!
        val uprightBitmap = decodeUprightBitmap(imagePath)
        val w = uprightBitmap.width
        val h = uprightBitmap.height

        val outDir = File(context.filesDir, "magic_wall_cache").apply { mkdirs() }
        // Clean older cached files to keep app storage tiny
        outDir.listFiles()?.sortedByDescending { it.lastModified() }?.drop(18)?.forEach { it.delete() }

        val ts = System.currentTimeMillis()
        val normalizedBgFile = File(outDir, "bg_$ts.jpg")
        FileOutputStream(normalizedBgFile).use { fos ->
            uprightBitmap.compress(Bitmap.CompressFormat.JPEG, 95, fos)
        }

        // 2. Run ML Kit directly on the upright bitmap (rotationDegrees = 0!)
        val inputImage = InputImage.fromBitmap(uprightBitmap, 0)

        val segResult = suspendCancellableCoroutine { cont ->
            segmenter.process(inputImage)
                .addOnSuccessListener { cont.resume(it) }
                .addOnFailureListener { cont.resumeWithException(it) }
        }

        val labels = try {
            suspendCancellableCoroutine<List<String>> { cont ->
                labeler.process(inputImage)
                    .addOnSuccessListener { list ->
                        cont.resume(list.sortedByDescending { it.confidence }.take(6).map { it.text })
                    }
                    .addOnFailureListener { cont.resume(emptyList()) }
            }
        } catch (_: Exception) {
            emptyList()
        }

        val mask = segResult.foregroundConfidenceMask
        var minX = w
        var minY = h
        var maxX = 0
        var maxY = 0
        var subjectPixels = 0

        val cutoutBitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val synthDepthBitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val srcPixels = IntArray(w * h)
        val cutoutPixels = IntArray(w * h)
        val depthPixels = IntArray(w * h)
        uprightBitmap.getPixels(srcPixels, 0, w, 0, 0, w, h)

        if (mask != null) {
            mask.rewind()
            for (y in 0 until h) {
                val groundRamp = (y.toFloat() / h.toFloat()) * 0.34f
                for (x in 0 until w) {
                    val idx = y * w + x
                    val conf = mask.get().coerceIn(0f, 1f)
                    val alphaNorm = ((conf - 0.36f) / 0.36f).coerceIn(0f, 1f)
                    val alpha = (alphaNorm * 255f).toInt()
                    if (alpha > 110) {
                        subjectPixels++
                        if (x < minX) minX = x
                        if (y < minY) minY = y
                        if (x > maxX) maxX = x
                        if (y > maxY) maxY = y
                    }
                    cutoutPixels[idx] = (alpha shl 24) or (srcPixels[idx] and 0x00FFFFFF)
                    val zNorm = max(groundRamp, conf * 0.88f + groundRamp * 0.25f).coerceIn(0f, 1f)
                    val zByte = (zNorm * 255f).toInt()
                    depthPixels[idx] = Color.argb(255, zByte, zByte, zByte)
                }
            }
            cutoutBitmap.setPixels(cutoutPixels, 0, w, 0, 0, w, h)
            synthDepthBitmap.setPixels(depthPixels, 0, w, 0, 0, w, h)
        } else {
            segResult.foregroundBitmap?.let { fg ->
                val scaled = Bitmap.createScaledBitmap(fg, w, h, true)
                scaled.getPixels(cutoutPixels, 0, w, 0, 0, w, h)
                cutoutBitmap.setPixels(cutoutPixels, 0, w, 0, 0, w, h)
                minX = (w * 0.2).toInt()
                minY = (h * 0.25).toInt()
                maxX = (w * 0.8).toInt()
                maxY = h
                subjectPixels = 1000
            }
        }

        val hasSubject = subjectPixels > (w * h * 0.015)

        val cutoutFile = File(outDir, "cutout_$ts.png")
        FileOutputStream(cutoutFile).use { fos ->
            cutoutBitmap.compress(Bitmap.CompressFormat.PNG, 100, fos)
        }

        val onnxDepthBitmap = tryRunOnnxDepthAnythingV2(uprightBitmap)
        val finalDepthBitmap = onnxDepthBitmap ?: synthDepthBitmap
        val engineUsed = if (onnxDepthBitmap != null) "DepthAnythingV2-NPU" else "MLKit-ContinuousDepth"

        val depthFile = File(outDir, "depth_$ts.png")
        FileOutputStream(depthFile).use { fos ->
            finalDepthBitmap.compress(Bitmap.CompressFormat.PNG, 95, fos)
        }

        uprightBitmap.recycle()
        cutoutBitmap.recycle()
        synthDepthBitmap.recycle()
        onnxDepthBitmap?.recycle()

        return NeuralDepthOutput(
            normalizedImagePath = normalizedBgFile.absolutePath,
            cutoutPath = cutoutFile.absolutePath,
            depthMapPath = depthFile.absolutePath,
            depthEngineUsed = engineUsed,
            imageWidth = w,
            imageHeight = h,
            left = if (hasSubject) minX.toDouble() / w else 0.2,
            top = if (hasSubject) minY.toDouble() / h else 0.25,
            right = if (hasSubject) maxX.toDouble() / w else 0.8,
            bottom = if (hasSubject) maxY.toDouble() / h else 1.0,
            labels = labels,
            hasSubject = hasSubject
        )
    }

    private fun tryRunOnnxDepthAnythingV2(bitmap: Bitmap): Bitmap? {
        val modelFile = File(context.filesDir, "models/depth_anything_v2_small.onnx")
        if (!modelFile.exists()) return null

        return try {
            val env = OrtEnvironment.getEnvironment()
            val opts = OrtSession.SessionOptions().apply {
                try { addNnapi() } catch (_: Exception) {}
            }
            val session = env.createSession(modelFile.absolutePath, opts)
            val inputSize = 518
            val resized = Bitmap.createScaledBitmap(bitmap, inputSize, inputSize, true)
            val pixels = IntArray(inputSize * inputSize)
            resized.getPixels(pixels, 0, inputSize, 0, 0, inputSize, inputSize)
            resized.recycle()

            val mean = floatArrayOf(0.485f, 0.456f, 0.406f)
            val std = floatArrayOf(0.229f, 0.224f, 0.225f)
            val buf = FloatBuffer.allocate(3 * inputSize * inputSize)
            val planeSize = inputSize * inputSize

            for (i in pixels.indices) {
                val p = pixels[i]
                buf.put(i, (((p shr 16) and 0xFF) / 255f - mean[0]) / std[0])
                buf.put(planeSize + i, (((p shr 8) and 0xFF) / 255f - mean[1]) / std[1])
                buf.put(2 * planeSize + i, ((p and 0xFF) / 255f - mean[2]) / std[2])
            }
            buf.rewind()

            val tensor = OnnxTensor.createTensor(
                env, buf, longArrayOf(1, 3, inputSize.toLong(), inputSize.toLong())
            )
            val results = session.run(mapOf(session.inputNames.first() to tensor))
            val rawOut = results[0].value

            val flat = FloatArray(planeSize)
            var minV = Float.MAX_VALUE
            var maxV = -Float.MAX_VALUE
            if (rawOut is Array<*>) {
                val d2 = rawOut[0] as? Array<FloatArray>
                if (d2 != null) {
                    for (y in 0 until inputSize) {
                        for (x in 0 until inputSize) {
                            val v = d2[y][x]
                            flat[y * inputSize + x] = v
                            minV = min(minV, v)
                            maxV = max(maxV, v)
                        }
                    }
                }
            }

            tensor.close()
            results.close()
            session.close()

            val range = max(maxV - minV, 1e-5f)
            val outPixels = IntArray(planeSize)
            for (i in flat.indices) {
                val bVal = (((flat[i] - minV) / range).coerceIn(0f, 1f) * 255f).toInt()
                outPixels[i] = Color.argb(255, bVal, bVal, bVal)
            }
            val smallDepth = Bitmap.createBitmap(inputSize, inputSize, Bitmap.Config.ARGB_8888)
            smallDepth.setPixels(outPixels, 0, inputSize, 0, 0, inputSize, inputSize)
            val fullDepth = Bitmap.createScaledBitmap(smallDepth, bitmap.width, bitmap.height, true)
            smallDepth.recycle()
            fullDepth
        } catch (_: Exception) {
            null
        }
    }
}
