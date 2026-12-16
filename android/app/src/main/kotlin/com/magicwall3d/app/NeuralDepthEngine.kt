package com.magicwall3d.app

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.*
import androidx.exifinterface.media.ExifInterface
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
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
    val hasSubject: Boolean,
    val removedTextBlocks: Int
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

    private val textRecognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }

    private fun decodeUprightBitmap(imagePath: String): Bitmap {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(imagePath, opts)
        val maxSide = max(opts.outWidth, opts.outHeight)
        var sampleSize = 1
        while (maxSide / sampleSize > 2800) {
            sampleSize *= 2
        }
        val raw = BitmapFactory.decodeFile(
            imagePath,
            BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
        ) ?: throw IllegalArgumentException("Failed to decode image at $imagePath")

        val matrix = Matrix()
        try {
            val exif = ExifInterface(imagePath)
            when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> { matrix.postRotate(90f); matrix.postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_TRANSVERSE -> { matrix.postRotate(270f); matrix.postScale(-1f, 1f) }
            }
        } catch (_: Exception) {}

        val rotated = if (!matrix.isIdentity) {
            val r = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
            if (r != raw) raw.recycle()
            r
        } else raw

        val longEdge = max(rotated.width, rotated.height)
        return if (longEdge > 2160) {
            val ratio = 2160f / longEdge.toFloat()
            val scaled = Bitmap.createScaledBitmap(
                rotated,
                (rotated.width * ratio).toInt().coerceAtLeast(1),
                (rotated.height * ratio).toInt().coerceAtLeast(1),
                true
            )
            if (scaled != rotated) rotated.recycle()
            scaled
        } else rotated
    }

    /**
     * Erases detected background text/clocks/dates using surrounding left-right horizontal
     * ambient gradient interpolation so solid & gradient wallpaper skies stay completely smooth!
     */
    private suspend fun eraseBackgroundTextBlocks(
        source: Bitmap,
        subjectMask: FloatBuffer?,
        cleanTopBackdrop: Boolean
    ): Pair<Bitmap, Int> {
        val w = source.width
        val h = source.height
        val mutable = source.copy(Bitmap.Config.ARGB_8888, true)
        val inputImage = InputImage.fromBitmap(mutable, 0)

        val blocks = try {
            suspendCancellableCoroutine<List<Rect>> { cont ->
                textRecognizer.process(inputImage)
                    .addOnSuccessListener { visionText ->
                        cont.resume(visionText.textBlocks.mapNotNull { it.boundingBox })
                    }
                    .addOnFailureListener { cont.resume(emptyList()) }
            }
        } catch (_: Exception) {
            emptyList()
        }

        val pixels = IntArray(w * h)
        mutable.getPixels(pixels, 0, w, 0, 0, w, h)

        val maskArr = FloatArray(w * h)
        if (subjectMask != null) {
            subjectMask.rewind()
            for (i in maskArr.indices) {
                if (subjectMask.hasRemaining()) maskArr[i] = subjectMask.get()
            }
            subjectMask.rewind()
        }

        // Helper: smoothly fill non-subject pixels inside a rect using left/right border colors
        fun smoothFillRegion(rect: Rect) {
            val pad = (w * 0.025f).toInt().coerceAtLeast(10)
            val l = (rect.left - pad).coerceIn(0, w - 1)
            val r = (rect.right + pad).coerceIn(0, w - 1)
            val t = (rect.top - pad).coerceIn(0, h - 1)
            val b = (rect.bottom + pad).coerceIn(0, h - 1)

            for (y in t..b) {
                val leftSampleX = (l - 12).coerceIn(0, w - 1)
                val rightSampleX = (r + 12).coerceIn(0, w - 1)
                val cL = pixels[y * w + leftSampleX]
                val cR = pixels[y * w + rightSampleX]
                val span = max(r - l, 1).toFloat()

                for (x in l..r) {
                    val idx = y * w + x
                    // Strictly preserve segmented foreground subject!
                    if (maskArr[idx] > 0.48f) continue

                    val frac = (x - l) / span
                    val rr = (Color.red(cL) * (1f - frac) + Color.red(cR) * frac).toInt().coerceIn(0, 255)
                    val gg = (Color.green(cL) * (1f - frac) + Color.green(cR) * frac).toInt().coerceIn(0, 255)
                    val bb = (Color.blue(cL) * (1f - frac) + Color.blue(cR) * frac).toInt().coerceIn(0, 255)
                    pixels[idx] = Color.argb(255, rr, gg, bb)
                }
            }
        }

        var removedCount = 0
        for (box in blocks) {
            // Erase any text block in the upper 62% OR small edge/UI chrome
            val isUpperOrEdge = box.top < (h * 0.62f) || box.bottom > (h * 0.92f)
            if (isUpperOrEdge) {
                smoothFillRegion(box)
                removedCount++
            }
        }

        // Optional "Deep Clean Top": sweeps the top 48% background band (preserving the subject!)
        // to erase huge stylized bubble clocks, ribbons, & top-bar icons cleanly!
        if (cleanTopBackdrop) {
            val topSweep = Rect((w * 0.04f).toInt(), 0, (w * 0.96f).toInt(), (h * 0.48f).toInt())
            smoothFillRegion(topSweep)
            // Also wipe bottom gesture pill bar
            val bottomBar = Rect((w * 0.20f).toInt(), (h * 0.96f).toInt(), (w * 0.80f).toInt(), h - 1)
            smoothFillRegion(bottomBar)
        }

        mutable.setPixels(pixels, 0, w, 0, 0, w, h)
        return Pair(mutable, removedCount)
    }

    suspend fun processImage(
        imagePath: String,
        removeBackgroundText: Boolean = false,
        cleanTopBackdrop: Boolean = false
    ): NeuralDepthOutput {
        val rawUpright = decodeUprightBitmap(imagePath)
        val w = rawUpright.width
        val h = rawUpright.height

        // 1. Run ML Kit Subject Segmentation FIRST so we know exactly where the hero subject is
        val segInput = InputImage.fromBitmap(rawUpright, 0)
        val segResult = suspendCancellableCoroutine { cont ->
            segmenter.process(segInput)
                .addOnSuccessListener { cont.resume(it) }
                .addOnFailureListener { cont.resumeWithException(it) }
        }

        // 2. Optionally remove background fonts/clocks/UI while protecting the segmented subject!
        var removedCount = 0
        val uprightBitmap = if (removeBackgroundText || cleanTopBackdrop) {
            val (cleaned, count) = eraseBackgroundTextBlocks(
                rawUpright,
                segResult.foregroundConfidenceMask,
                cleanTopBackdrop
            )
            removedCount = count
            rawUpright.recycle()
            cleaned
        } else {
            rawUpright
        }

        val outDir = File(context.filesDir, "magic_wall_cache").apply { mkdirs() }
        outDir.listFiles()?.sortedByDescending { it.lastModified() }?.drop(18)?.forEach { it.delete() }

        val ts = System.currentTimeMillis()
        val normalizedBgFile = File(outDir, "bg_$ts.jpg")
        FileOutputStream(normalizedBgFile).use { fos ->
            uprightBitmap.compress(Bitmap.CompressFormat.JPEG, 95, fos)
        }

        // 3. Semantic Image Labeling
        val labels = try {
            suspendCancellableCoroutine<List<String>> { cont ->
                labeler.process(InputImage.fromBitmap(uprightBitmap, 0))
                    .addOnSuccessListener { list ->
                        cont.resume(list.sortedByDescending { it.confidence }.take(6).map { it.text })
                    }
                    .addOnFailureListener { cont.resume(emptyList()) }
            }
        } catch (_: Exception) {
            emptyList()
        }

        // 4. Build Crisp Subject Cutout PNG & Continuous Depth Map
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
            hasSubject = hasSubject,
            removedTextBlocks = removedCount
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
