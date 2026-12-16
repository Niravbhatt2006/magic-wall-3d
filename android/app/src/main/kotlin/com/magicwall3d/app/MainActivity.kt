package com.magicwall3d.app

import android.app.WallpaperManager
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Gainmap
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity(), SensorEventListener {

    private val channelName = "com.magicwall3d.app/depth_engine"
    private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var latestLuxNormalized: Double = 0.5

    override fun onResume() {
        super.onResume()
        val sm = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        sm.getDefaultSensor(Sensor.TYPE_LIGHT)?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_UI)
        }
    }

    override fun onPause() {
        super.onPause()
        val sm = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        sm.unregisterListener(this)
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event?.sensor?.type == Sensor.TYPE_LIGHT) {
            latestLuxNormalized = (event.values[0] / 400.0).coerceIn(0.0, 1.0)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val depthEngine = NeuralDepthEngine(applicationContext)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "analyzeAndBuildDepthMap" -> {
                        val imagePath = call.argument<String>("imagePath")
                        val removeText = call.argument<Boolean>("removeBackgroundText") ?: false
                        val cleanTop = call.argument<Boolean>("cleanTopBackdrop") ?: false
                        if (imagePath.isNullOrEmpty()) {
                            result.error("INVALID_ARG", "imagePath is required", null)
                            return@setMethodCallHandler
                        }
                        ioScope.launch {
                            try {
                                val out = depthEngine.processImage(imagePath, removeText, cleanTop)
                                withContext(Dispatchers.Main) {
                                    result.success(
                                        mapOf(
                                            "normalizedImagePath" to out.normalizedImagePath,
                                            "cutoutPath" to out.cutoutPath,
                                            "depthMapPath" to out.depthMapPath,
                                            "depthEngineUsed" to out.depthEngineUsed,
                                            "imageWidth" to out.imageWidth,
                                            "imageHeight" to out.imageHeight,
                                            "bounds" to mapOf(
                                                "left" to out.left,
                                                "top" to out.top,
                                                "right" to out.right,
                                                "bottom" to out.bottom
                                            ),
                                            "labels" to out.labels,
                                            "hasSubject" to out.hasSubject,
                                            "removedTextBlocks" to out.removedTextBlocks
                                        )
                                    )
                                }
                            } catch (e: Exception) {
                                withContext(Dispatchers.Main) {
                                    result.error("DEPTH_ERROR", e.localizedMessage, null)
                                }
                            }
                        }
                    }

                    "getAmbientLux" -> result.success(latestLuxNormalized)

                    "getAppCacheDir" -> result.success(applicationContext.filesDir.absolutePath)

                    "saveGeminiApiKey" -> {
                        val k = call.argument<String>("apiKey") ?: ""
                        applicationContext
                            .getSharedPreferences(MagicWall3DService.PREFS_NAME, Context.MODE_PRIVATE)
                            .edit()
                            .putString("gemini_api_key", k)
                            .apply()
                        result.success(true)
                    }

                    "loadGeminiApiKey" -> {
                        val k = applicationContext
                            .getSharedPreferences(MagicWall3DService.PREFS_NAME, Context.MODE_PRIVATE)
                            .getString("gemini_api_key", "") ?: ""
                        result.success(k)
                    }

                    "syncLiveWallpaperConfig" -> {
                        saveConfig(call.argument<String>("configJson") ?: "")
                        result.success(true)
                    }

                    "applyLiveWallpaper" -> {
                        saveConfig(call.argument<String>("configJson") ?: "")
                        try {
                            val intent = Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER).apply {
                                putExtra(
                                    WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT,
                                    ComponentName(this@MainActivity, MagicWall3DService::class.java)
                                )
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            startActivity(Intent(WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER))
                            result.success(true)
                        }
                    }

                    "exportHdrAndLockStarBundle" -> {
                        val configJson = call.argument<String>("configJson") ?: ""
                        ioScope.launch {
                            try {
                                val json = JSONObject(configJson)
                                val bgPath = json.optString("originalImagePath")
                                val depthPath = json.optString("depthMapPath")
                                val fgPath = json.optString("foregroundCutoutPath")
                                val blurSigma = json.optDouble("backgroundBlurSigma", 0.0).toFloat()
                                val lutPreset = json.optString("backgroundLut", "none")
                                val wantHdr = json.optBoolean("enableUltraHdrGainMap", true)

                                val rawBg = BitmapFactory.decodeFile(bgPath)
                                val gradedFile = File(cacheDir, "export_bg_${System.currentTimeMillis()}.jpg")
                                var hdrMode = "SDR"

                                if (rawBg != null) {
                                    val graded = MagicWall3DService.prebakeBlurredBackground(rawBg, blurSigma, lutPreset)
                                    if (wantHdr && Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                                        val depthBmp = if (depthPath.isNotEmpty() && File(depthPath).exists()) BitmapFactory.decodeFile(depthPath) else null
                                        attachSaliencyGainmap(graded, depthBmp)
                                        depthBmp?.recycle()
                                        hdrMode = "Ultra HDR (ISO 21496-1)"
                                    }
                                    FileOutputStream(gradedFile).use { fos ->
                                        graded.compress(Bitmap.CompressFormat.JPEG, 96, fos)
                                    }
                                    rawBg.recycle()
                                    graded.recycle()
                                }

                                val bgUri = saveFileToPictures(
                                    if (gradedFile.exists()) gradedFile else File(bgPath),
                                    "MagicWall3D_${if (hdrMode.startsWith("Ultra")) "UltraHDR" else "BG"}_${System.currentTimeMillis()}.jpg",
                                    "image/jpeg"
                                )
                                val fgUri = saveFileToPictures(
                                    File(fgPath),
                                    "MagicWall3D_Cutout_${System.currentTimeMillis()}.png",
                                    "image/png"
                                )
                                gradedFile.delete()

                                withContext(Dispatchers.Main) {
                                    result.success(mapOf("wallpaperUri" to bgUri, "cutoutUri" to fgUri, "hdrMode" to hdrMode))
                                }
                            } catch (e: Exception) {
                                withContext(Dispatchers.Main) {
                                    result.error("EXPORT_ERROR", e.localizedMessage, null)
                                }
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun attachSaliencyGainmap(target: Bitmap, depthMap: Bitmap?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        val gw = (target.width / 4).coerceAtLeast(64)
        val gh = (target.height / 4).coerceAtLeast(64)
        val scaledSrc = Bitmap.createScaledBitmap(target, gw, gh, true)
        val scaledDepth = depthMap?.let { Bitmap.createScaledBitmap(it, gw, gh, true) }

        val gainContents = Bitmap.createBitmap(gw, gh, Bitmap.Config.ARGB_8888)
        val srcPx = IntArray(gw * gh)
        val depthPx = IntArray(gw * gh)
        scaledSrc.getPixels(srcPx, 0, gw, 0, 0, gw, gh)
        scaledDepth?.getPixels(depthPx, 0, gw, 0, 0, gw, gh)

        val alphaPx = IntArray(gw * gh)
        for (i in srcPx.indices) {
            val p = srcPx[i]
            val luma = (0.299f * Color.red(p) + 0.587f * Color.green(p) + 0.114f * Color.blue(p)) / 255f
            val depthBoost = if (scaledDepth != null) (Color.red(depthPx[i]) / 255f) else 0.7f
            val gain = ((luma - 0.52f).coerceAtLeast(0f) * 2.1f * (0.45f + 0.55f * depthBoost)).coerceIn(0f, 1f)
            val byteVal = (gain * 255f).toInt()
            alphaPx[i] = Color.argb(byteVal, byteVal, byteVal, byteVal)
        }
        gainContents.setPixels(alphaPx, 0, gw, 0, 0, gw, gh)

        val gainmap = Gainmap(gainContents).apply {
            setRatioMax(3.0f, 3.0f, 3.0f)
            setRatioMin(1.0f, 1.0f, 1.0f)
            setDisplayRatioForFullHdr(3.0f)
            setMinDisplayRatioForHdrTransition(1.0f)
        }
        target.gainmap = gainmap
        scaledSrc.recycle()
        scaledDepth?.recycle()
    }

    private fun saveConfig(configJson: String) {
        applicationContext
            .getSharedPreferences(MagicWall3DService.PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(MagicWall3DService.KEY_CONFIG_JSON, configJson)
            .apply()
    }

    private fun saveFileToPictures(file: File, displayName: String, mimeType: String): String {
        if (!file.exists()) return ""
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/MagicWall3D")
            }
        }
        val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return ""
        contentResolver.openOutputStream(uri)?.use { out -> file.inputStream().use { input -> input.copyTo(out) } }
        return uri.toString()
    }
}
