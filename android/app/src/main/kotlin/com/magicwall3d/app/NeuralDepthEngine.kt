package com.magicwall3d.app

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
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
    val cutoutPath: String,
    val depthMapPath: String,
    val depthEngineUsed: String,
    val left: Double,
    val top: Double,
    val right: Double,
    val bottom: Double,
    val labels: List<String>,
    val hasSubject: Boolean
)

/**
 * Dual-Mode On-Device Neural Depth Engine:
 * - If 'depth_anything_v2_small.onnx' is present in filesDir/models/ or assets/,
 *   runs full monocular 2.5D Depth Anything V2 on Snapdragon Hexagon NPU / NNAPI via ONNX Runtime 1.32.
 * - Otherwise, instantaneously synthesizes a smooth continuous 2.5D Depth Map from
 *   ML Kit Subject Segmentation's float confidence field + perspective ground plane
 *   so the APK stays ~15MB and works zero-setup out-of-the-box!
 */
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

    suspend fun processImage(imagePath: String): NeuralDepthOutput {
        val srcFile = File(imagePath)
        val inputImage = InputImage.fromFilePath(context, Uri.fromFile(srcFile))
        val originalBitmap = BitmapFactory.decodeFile(imagePath)
            ?: throw IllegalArgumentException("Failed to decode image at $imagePath")

        // 1. Run On-Device ML Kit Subject Segmentation
        val segResult = suspendCancellableCoroutine { cont ->
            segmenter.process(inputImage)
                .addOnSuccessListener { cont.resume(it) }
                .addOnFailureListener { cont.resumeWithException(it) }
        }

        // 2. Run On-Device Semantic Image Labeling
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

        val w = originalBitmap.width
        val h = originalBitmap.height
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
        originalBitmap.getPixels(srcPixels, 0, w, 0, 0, w, h)

        if (mask != null) {
            mask.rewind()
            for (y in 0 until h) {
                val groundRamp = (y.toFloat() / h.toFloat()) * 0.34f // Perspective floor gradient
                for (x in 0 until w) {
                    val idx = y * w + x
                    val conf = mask.get().coerceIn(0f, 1f)

                    // Smooth feathered alpha cutout
                    val alphaNorm = ((conf - 0.34f) / 0.38f).coerceIn(0f, 1f)
                    val alpha = (alphaNorm * 255f).toInt()
                    if (alpha > 110) {
                        subjectPixels++
                        if (x < minX) minX = x
                        if (y < minY) minY = y
                        if (x > maxX) maxX = x
                        if (y > maxY) maxY = y
                    }
                    cutoutPixels[idx] = (alpha shl 24) or (srcPixels[idx] and 0x00FFFFFF)

                    // Continuous 2.5D depth field (foreground = 0.62..1.0, background = 0.05..0.38)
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
        val outDir = File(context.filesDir, "magic_wall_cache").apply { mkdirs() }
        val ts = System.currentTimeMillis()

        val cutoutFile = File(outDir, "cutout_$ts.png")
        FileOutputStream(cutoutFile).use { fos ->
            cutoutBitmap.compress(Bitmap.CompressFormat.PNG, 100, fos)
        }

        // 3. Optional Full Depth Anything V2 Small ONNX inference on NPU/NNAPI if model installed
        val onnxDepthBitmap = tryRunOnnxDepthAnythingV2(originalBitmap)
        val finalDepthBitmap = onnxDepthBitmap ?: synthDepthBitmap
        val engineUsed = if (onnxDepthBitmap != null) "DepthAnythingV2-NPU" else "MLKit-ContinuousDepth"

        val depthFile = File(outDir, "depth_$ts.png")
        FileOutputStream(depthFile).use { fos ->
            finalDepthBitmap.compress(Bitmap.CompressFormat.PNG, 95, fos)
        }

        originalBitmap.recycle()
        cutoutBitmap.recycle()
        synthDepthBitmap.recycle()
        onnxDepthBitmap?.recycle()

        return NeuralDepthOutput(
            cutoutPath = cutoutFile.absolutePath,
            depthMapPath = depthFile.absolutePath,
            depthEngineUsed = engineUsed,
            left = if (hasSubject) minX.toDouble() / w else 0.2,
            top = if (hasSubject) minY.toDouble() / h else 0.25,
            right = if (hasSubject) maxX.toDouble() / w else 0.8,
            bottom = if (hasSubject) maxY.toDouble() / h else 1.0,
            labels = labels,
            hasSubject = hasSubject
        )
    }

    /**
     * Runs onnx-community/depth-anything-v2-small-ONNX (518x518 fp16/int8) if placed in:
     * /data/data/com.magicwall3d.app/files/models/depth_anything_v2_small.onnx
     */
    private fun tryRunOnnxDepthAnythingV2(bitmap: Bitmap): Bitmap? {
        val modelFile = File(context.filesDir, "models/depth_anything_v2_small.onnx")
        if (!modelFile.exists()) return null

        return try {
            val env = OrtEnvironment.getEnvironment()
            val opts = OrtSession.SessionOptions().apply {
                try {
                    addNnapi() // Hardware NPU / GPU delegation on Snapdragon 8 Gen 2
                } catch (_: Exception) {
                }
            }
            val session = env.createSession(modelFile.absolutePath, opts)
            val inputSize = 518
            val resized = Bitmap.createScaledBitmap(bitmap, inputSize, inputSize, true)
            val pixels = IntArray(inputSize * inputSize)
            resized.getPixels(pixels, 0, inputSize, 0, 0, inputSize, inputSize)
            resized.recycle()

            // ImageNet normalized NCHW tensor [1, 3, 518, 518]
            val mean = floatArrayOf(0.485f, 0.456f, 0.406f)
            val std = floatArrayOf(0.229f, 0.224f, 0.225f)
            val buf = FloatBuffer.allocate(3 * inputSize * inputSize)
            val planeSize = inputSize * inputSize

            for (i in pixels.indices) {
                val p = pixels[i]
                val r = (((p shr 16) and 0xFF) / 255f - mean[0]) / std[0]
                val g = (((p shr 8) and 0xFF) / 255f - mean[1]) / std[1]
                val b = ((p and 0xFF) / 255f - mean[2]) / std[2]
                buf.put(i, r)
                buf.put(planeSize + i, g)
                buf.put(2 * planeSize + i, b)
            }
            buf.rewind()

            val inputName = session.inputNames.first()
            val tensor = OnnxTensor.createTensor(
                env,
                buf,
                longArrayOf(1, 3, inputSize.toLong(), inputSize.toLong())
            )
            val results = session.run(mapOf(inputName to tensor))
            val rawOut = results[0].value

            // Normalize output depth map to [0..255]
            val flat = FloatArray(planeSize)
            var minV = Float.MAX_VALUE
            var maxV = -Float.MAX_VALUE
            when (rawOut) {
                is Array<*> -> {
                    val d2 = (rawOut[0] as? Array<FloatArray>)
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
            }

            tensor.close()
            results.close()
            session.close()

            val range = max(maxV - minV, 1e-5f)
            val outPixels = IntArray(planeSize)
            for (i in flat.indices) {
                val norm = ((flat[i] - minV) / range).coerceIn(0f, 1f)
                val bVal = (norm * 255f).toInt()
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
