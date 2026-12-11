package com.magicwall3d.app

import android.app.WallpaperColors
import android.content.Context
import android.content.SharedPreferences
import android.graphics.*
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.wallpaper.WallpaperService
import android.view.MotionEvent
import android.view.SurfaceHolder
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.*
import kotlin.math.abs
import kotlin.math.max

class MagicWall3DService : WallpaperService() {

    companion object {
        const val PREFS_NAME = "magic_wall_3d_prefs"
        const val KEY_CONFIG_JSON = "active_config_json"

        private const val AGSL_DEPTH_25D = """
            uniform shader uColorTex;
            uniform shader uDepthTex;
            uniform float2 uResolution;
            uniform float2 uTilt;
            uniform float uTime;
            uniform float uAmbientLux;
            uniform float uParallaxAmt;
            uniform float uRelightAmt;
            uniform float uFogAmt;
            uniform float2 uTouchPos;
            uniform float uTouchRipple;
            uniform float3 uAccentColor;

            float3 computeNormal(float2 pos) {
                float dL = uDepthTex.eval(clamp(pos - float2(2.0, 0.0), float2(1.0), uResolution - float2(1.0))).r;
                float dR = uDepthTex.eval(clamp(pos + float2(2.0, 0.0), float2(1.0), uResolution - float2(1.0))).r;
                float dD = uDepthTex.eval(clamp(pos - float2(0.0, 2.0), float2(1.0), uResolution - float2(1.0))).r;
                float dU = uDepthTex.eval(clamp(pos + float2(0.0, 2.0), float2(1.0), uResolution - float2(1.0))).r;
                return normalize(float3((dL - dR) * 3.2, (dD - dU) * 3.2, 1.0));
            }

            half4 main(float2 fragCoord) {
                float2 uv = fragCoord / uResolution;

                float2 ripplePx = float2(0.0);
                if (uTouchRipple > 0.005) {
                    float2 d = uv - uTouchPos;
                    float dist = length(float2(d.x * (uResolution.x / uResolution.y), d.y));
                    float wave = sin(dist * 34.0 - uTime * 9.0) * exp(-dist * 5.0) * uTouchRipple;
                    ripplePx = normalize(d + float2(0.0001)) * (wave * uResolution.x * 0.014);
                }

                float2 parallaxPx = uTilt * (uResolution.x * 0.036 * uParallaxAmt);
                float2 curPos = fragCoord + ripplePx;
                float layerDepth = 1.0;
                const float stepSize = 0.125;

                for (int i = 0; i < 8; i++) {
                    float sampledDepth = uDepthTex.eval(clamp(curPos, float2(1.0), uResolution - float2(1.0))).r;
                    if (sampledDepth >= layerDepth) { break; }
                    curPos -= parallaxPx * stepSize;
                    layerDepth -= stepSize;
                }

                float2 finalPos = clamp(curPos, float2(1.0), uResolution - float2(1.0));
                float3 albedo = uColorTex.eval(finalPos).rgb;
                float depth = uDepthTex.eval(finalPos).r;

                if (uTouchRipple > 0.02) {
                    float rCh = uColorTex.eval(clamp(finalPos + ripplePx * 0.55, float2(1.0), uResolution - float2(1.0))).r;
                    float bCh = uColorTex.eval(clamp(finalPos - ripplePx * 0.55, float2(1.0), uResolution - float2(1.0))).b;
                    albedo = mix(albedo, float3(rCh, albedo.g, bCh), uTouchRipple * 0.6);
                }

                float3 relight = float3(0.0);
                if (uRelightAmt > 0.01) {
                    float3 normal = computeNormal(finalPos);
                    float3 lightDir = normalize(float3(uTilt.x * 1.8, -uTilt.y * 1.8, 0.85));
                    float3 viewDir = float3(0.0, 0.0, 1.0);
                    float3 halfVec = normalize(lightDir + viewDir);

                    float spec = pow(max(dot(normal, halfVec), 0.0), 26.0) * smoothstep(0.38, 0.86, depth);
                    float fresnel = pow(1.0 - max(dot(normal, viewDir), 0.0), 2.8) * smoothstep(0.42, 0.92, depth);
                    float luxAdapt = mix(1.35, 0.55, clamp(uAmbientLux, 0.0, 1.0));
                    relight = uAccentColor * (spec * 0.42 + fresnel * 0.30) * uRelightAmt * luxAdapt;
                }

                float3 atmosphere = float3(0.0);
                if (uFogAmt > 0.01) {
                    float bgMask = 1.0 - smoothstep(0.44, 0.64, depth);
                    float w1 = sin(uv.x * 4.8 + uTime * 0.45) * cos(uv.y * 3.4 - uTime * 0.28);
                    float w2 = cos((uv.x + uv.y) * 6.5 - uTime * 0.35);
                    float mist = clamp(0.5 + 0.3 * w1 + 0.2 * w2, 0.0, 1.0);
                    atmosphere = uAccentColor * (0.14 * mist * uFogAmt) * bgMask;
                }

                return half4(half3(clamp(albedo + relight + atmosphere, 0.0, 1.0)), 1.0);
            }
        """

        fun lutMatrixFor(preset: String): ColorMatrix {
            return when (preset) {
                "cinematicTealOrange" -> ColorMatrix(floatArrayOf(1.12f, 0.04f, -0.06f, 0f, 4f, -0.02f, 1.02f, 0.04f, 0f, 2f, -0.08f, 0.08f, 1.15f, 0f, 8f, 0f, 0f, 0f, 1f, 0f))
                "moodyMatte" -> ColorMatrix(floatArrayOf(0.88f, 0.05f, 0.05f, 0f, 14f, 0.04f, 0.88f, 0.05f, 0f, 14f, 0.05f, 0.05f, 0.92f, 0f, 18f, 0f, 0f, 0f, 1f, 0f))
                "goldenHour" -> ColorMatrix(floatArrayOf(1.18f, 0.06f, 0f, 0f, 10f, 0.04f, 1.04f, 0f, 0f, 4f, 0f, 0f, 0.84f, 0f, -6f, 0f, 0f, 0f, 1f, 0f))
                "cyberNeon" -> ColorMatrix(floatArrayOf(1.22f, -0.05f, 0.14f, 0f, -4f, -0.04f, 0.96f, 0.10f, 0f, 0f, 0.12f, 0.08f, 1.30f, 0f, 12f, 0f, 0f, 0f, 1f, 0f))
                "noirHighContrast" -> ColorMatrix(floatArrayOf(0.36f, 0.71f, 0.08f, 0f, -22f, 0.36f, 0.71f, 0.08f, 0f, -22f, 0.36f, 0.71f, 0.08f, 0f, -22f, 0f, 0f, 0f, 1f, 0f))
                "vividPop" -> ColorMatrix(floatArrayOf(1.22f, -0.10f, -0.10f, 0f, 4f, -0.10f, 1.22f, -0.10f, 0f, 4f, -0.10f, -0.10f, 1.22f, 0f, 4f, 0f, 0f, 0f, 1f, 0f))
                else -> ColorMatrix()
            }
        }

        fun prebakeBlurredBackground(source: Bitmap, blurSigma: Float, lutPreset: String): Bitmap {
            val out = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                colorFilter = ColorMatrixColorFilter(lutMatrixFor(lutPreset))
            }
            if (blurSigma <= 0.5f) {
                canvas.drawBitmap(source, 0f, 0f, paint)
                return out
            }
            val factor = (1f + blurSigma * 0.65f).coerceIn(1.5f, 16f)
            val smallW = (source.width / factor).toInt().coerceAtLeast(32)
            val smallH = (source.height / factor).toInt().coerceAtLeast(32)
            val tiny = Bitmap.createScaledBitmap(source, smallW, smallH, true)
            canvas.drawBitmap(tiny, null, Rect(0, 0, source.width, source.height), paint)
            tiny.recycle()
            return out
        }
    }

    override fun onCreateEngine(): Engine = DepthEngine()

    inner class DepthEngine : Engine(), SensorEventListener,
        SharedPreferences.OnSharedPreferenceChangeListener {

        private val prefs by lazy { applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE) }
        private val sensorManager by lazy { getSystemService(Context.SENSOR_SERVICE) as SensorManager }
        private val handler = Handler(Looper.getMainLooper())

        private var visible = false
        private var config: JSONObject? = null
        private var gradedBgBitmap: Bitmap? = null
        private var depthBitmap: Bitmap? = null
        private var fgBitmap: Bitmap? = null
        private var activeTypeface: Typeface = Typeface.DEFAULT_BOLD

        private var agslShader: RuntimeShader? = null
        private var bgBitmapShader: BitmapShader? = null
        private var depthBitmapShader: BitmapShader? = null
        private var lastSurfaceW = 0
        private var lastSurfaceH = 0
        private var lastBgTransformSig = ""

        private val rotMatrix = FloatArray(9)
        private val orientation = FloatArray(3)
        private var basePitch: Float? = null
        private var baseRoll: Float? = null
        private var tiltX = 0f
        private var tiltY = 0f
        private var prevTiltX = 0f
        private var prevTiltY = 0f
        private var ambientLuxNorm = 0.5f
        private var touchX = 0.5f
        private var touchY = 0.5f
        private var touchRipple = 0f
        private val startTimeMs = System.currentTimeMillis()

        private val frameRunnable = object : Runnable {
            override fun run() {
                if (!visible) return
                drawFrame()
                if (touchRipple > 0.005f) touchRipple *= 0.92f else touchRipple = 0f
                val motionDelta = abs(tiltX - prevTiltX) + abs(tiltY - prevTiltY)
                prevTiltX = tiltX
                prevTiltY = tiltY
                val fogActive = (config?.optDouble("atmosphericFogIntensity", 0.0) ?: 0.0) > 0.03
                val delayMs = when {
                    touchRipple > 0.01f || motionDelta > 0.002f -> 12L
                    fogActive -> 33L
                    else -> 250L
                }
                handler.postDelayed(this, delayMs)
            }
        }

        override fun onCreate(surfaceHolder: SurfaceHolder?) {
            super.onCreate(surfaceHolder)
            setTouchEventsEnabled(true)
            prefs.registerOnSharedPreferenceChangeListener(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                try { agslShader = RuntimeShader(AGSL_DEPTH_25D) } catch (_: Exception) { agslShader = null }
            }
            reloadConfig()
        }

        override fun onDestroy() {
            prefs.unregisterOnSharedPreferenceChangeListener(this)
            unregisterSensors()
            handler.removeCallbacks(frameRunnable)
            gradedBgBitmap?.recycle()
            depthBitmap?.recycle()
            fgBitmap?.recycle()
            super.onDestroy()
        }

        override fun onComputeColors(): WallpaperColors? {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O_MR1) return null
            val cfg = config ?: return null
            return WallpaperColors(
                Color.valueOf(cfg.optInt("clockPrimaryColor", Color.WHITE)),
                Color.valueOf(cfg.optInt("clockAccentColor", Color.LTGRAY)),
                null
            )
        }

        override fun onTouchEvent(event: MotionEvent?) {
            super.onTouchEvent(event)
            if (event == null) return
            if (!(config?.optBoolean("enableTouchRipple", true) ?: true)) return
            if (event.action == MotionEvent.ACTION_DOWN || event.action == MotionEvent.ACTION_MOVE) {
                if (lastSurfaceW > 0 && lastSurfaceH > 0) {
                    touchX = (event.x / lastSurfaceW.toFloat()).coerceIn(0f, 1f)
                    touchY = (event.y / lastSurfaceH.toFloat()).coerceIn(0f, 1f)
                    touchRipple = 1.0f
                }
            }
        }

        override fun onSharedPreferenceChanged(sp: SharedPreferences?, key: String?) {
            if (key == KEY_CONFIG_JSON) {
                reloadConfig()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) notifyColorsChanged()
                if (visible) drawFrame()
            }
        }

        override fun onVisibilityChanged(isVisible: Boolean) {
            visible = isVisible
            if (isVisible) {
                basePitch = null
                baseRoll = null
                registerSensors()
                handler.removeCallbacks(frameRunnable)
                handler.post(frameRunnable)
            } else {
                unregisterSensors()
                handler.removeCallbacks(frameRunnable)
            }
        }

        private fun registerSensors() {
            val rotVec = sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
                ?: sensorManager.getDefaultSensor(Sensor.TYPE_GYROSCOPE)
            rotVec?.let { sensorManager.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
            sensorManager.getDefaultSensor(Sensor.TYPE_LIGHT)?.let {
                sensorManager.registerListener(this, it, SensorManager.SENSOR_DELAY_UI)
            }
        }

        private fun unregisterSensors() = sensorManager.unregisterListener(this)

        override fun onSensorChanged(event: SensorEvent?) {
            if (event == null) return
            when (event.sensor.type) {
                Sensor.TYPE_ROTATION_VECTOR -> {
                    SensorManager.getRotationMatrixFromVector(rotMatrix, event.values)
                    SensorManager.getOrientation(rotMatrix, orientation)
                    val pitch = orientation[1]
                    val roll = orientation[2]
                    if (basePitch == null) { basePitch = pitch; baseRoll = roll }
                    basePitch = basePitch!! * 0.992f + pitch * 0.008f
                    baseRoll = baseRoll!! * 0.992f + roll * 0.008f
                    tiltX = tiltX * 0.82f + ((roll - baseRoll!!) * 2.2f).coerceIn(-1f, 1f) * 0.18f
                    tiltY = tiltY * 0.82f + ((pitch - basePitch!!) * 2.2f).coerceIn(-1f, 1f) * 0.18f
                }
                Sensor.TYPE_GYROSCOPE -> {
                    tiltX = (tiltX * 0.88f + event.values[1] * 0.14f).coerceIn(-1f, 1f)
                    tiltY = (tiltY * 0.88f + event.values[0] * 0.14f).coerceIn(-1f, 1f)
                }
                Sensor.TYPE_LIGHT -> ambientLuxNorm = (event.values[0] / 400f).coerceIn(0f, 1f)
            }
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

        private fun reloadConfig() {
            val raw = prefs.getString(KEY_CONFIG_JSON, null) ?: return
            try {
                val json = JSONObject(raw)
                config = json
                val bgPath = json.optString("originalImagePath")
                val depthPath = json.optString("depthMapPath")
                val fgPath = json.optString("foregroundCutoutPath")
                val blurSigma = json.optDouble("backgroundBlurSigma", 0.0).toFloat()
                val lutPreset = json.optString("backgroundLut", "none")

                if (bgPath.isNotEmpty() && File(bgPath).exists()) {
                    val rawBg = BitmapFactory.decodeFile(bgPath)
                    if (rawBg != null) {
                        gradedBgBitmap?.recycle()
                        gradedBgBitmap = prebakeBlurredBackground(rawBg, blurSigma, lutPreset)
                        rawBg.recycle()
                        bgBitmapShader = null
                    }
                }
                if (depthPath.isNotEmpty() && File(depthPath).exists()) {
                    depthBitmap?.recycle()
                    depthBitmap = BitmapFactory.decodeFile(depthPath)
                    depthBitmapShader = null
                }
                if (fgPath.isNotEmpty() && File(fgPath).exists()) {
                    fgBitmap?.recycle()
                    fgBitmap = BitmapFactory.decodeFile(fgPath)
                }

                val customFont = json.optString("customFontPath", "")
                activeTypeface = if (customFont.isNotEmpty() && File(customFont).exists()) {
                    Typeface.createFromFile(customFont)
                } else {
                    when (json.optString("fontFamily")) {
                        "Playfair Display", "Cinzel", "Bodoni Moda", "Abril Fatface" -> Typeface.SERIF
                        "Anton", "Bebas Neue", "Oswald", "Syne" -> Typeface.create("sans-serif-condensed", Typeface.BOLD)
                        "Orbitron" -> Typeface.MONOSPACE
                        else -> Typeface.create("sans-serif-medium", Typeface.BOLD)
                    }
                }
            } catch (_: Exception) {
            }
        }

        private fun prepareShaderTextures(w: Float, h: Float, bgZoom: Float, bgOffX: Float, bgOffY: Float) {
            val bg = gradedBgBitmap ?: return
            val depth = depthBitmap ?: return
            val sig = "${w.toInt()}x${h.toInt()}:$bgZoom:$bgOffX:$bgOffY"
            if (bgBitmapShader != null && depthBitmapShader != null && lastBgTransformSig == sig) return
            lastSurfaceW = w.toInt()
            lastSurfaceH = h.toInt()
            lastBgTransformSig = sig

            val bgScale = max(w / bg.width, h / bg.height) * bgZoom * 1.04f
            val bgMat = Matrix().apply {
                postScale(bgScale, bgScale)
                postTranslate((w - bg.width * bgScale) * 0.5f + w * bgOffX, (h - bg.height * bgScale) * 0.5f + h * bgOffY)
            }
            bgBitmapShader = BitmapShader(bg, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(bgMat) }

            val dScale = max(w / depth.width, h / depth.height) * bgZoom * 1.04f
            val dMat = Matrix().apply {
                postScale(dScale, dScale)
                postTranslate((w - depth.width * dScale) * 0.5f + w * bgOffX, (h - depth.height * dScale) * 0.5f + h * bgOffY)
            }
            depthBitmapShader = BitmapShader(depth, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(dMat) }
        }

        private fun drawFrame() {
            val holder = surfaceHolder
            var canvas: Canvas? = null
            try {
                canvas = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) holder.lockHardwareCanvas() else holder.lockCanvas()
                if (canvas == null) return

                val w = canvas.width.toFloat()
                val h = canvas.height.toFloat()
                canvas.drawColor(Color.BLACK)

                val cfg = config ?: return
                val bg = gradedBgBitmap ?: return

                val bgZoom = cfg.optDouble("bgZoom", 1.0).toFloat()
                val bgOffX = cfg.optDouble("bgOffsetX", 0.0).toFloat()
                val bgOffY = cfg.optDouble("bgOffsetY", 0.0).toFloat()
                val parallaxStrength = cfg.optDouble("parallaxStrength", 0.72).toFloat()
                val relightAmt = cfg.optDouble("relightingIntensity", 0.62).toFloat()
                val fogAmt = cfg.optDouble("atmosphericFogIntensity", 0.28).toFloat()
                val useLux = cfg.optBoolean("enableAmbientLuxSync", true)
                val accentColorInt = cfg.optInt("clockAccentColor", Color.WHITE)

                // LAYER 1: Background (AGSL 2.5D GPU Shader on Android 13+)
                val shader = agslShader
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && shader != null && depthBitmap != null) {
                    prepareShaderTextures(w, h, bgZoom, bgOffX, bgOffY)
                    val cShader = bgBitmapShader
                    val dShader = depthBitmapShader
                    if (cShader != null && dShader != null) {
                        shader.setInputShader("uColorTex", cShader)
                        shader.setInputShader("uDepthTex", dShader)
                        shader.setFloatUniform("uResolution", w, h)
                        shader.setFloatUniform("uTilt", tiltX, tiltY)
                        shader.setFloatUniform("uTime", (System.currentTimeMillis() - startTimeMs) / 1000f)
                        shader.setFloatUniform("uAmbientLux", if (useLux) ambientLuxNorm else 0.5f)
                        shader.setFloatUniform("uParallaxAmt", parallaxStrength)
                        shader.setFloatUniform("uRelightAmt", relightAmt)
                        shader.setFloatUniform("uFogAmt", fogAmt)
                        shader.setFloatUniform("uTouchPos", touchX, touchY)
                        shader.setFloatUniform("uTouchRipple", touchRipple)
                        shader.setFloatUniform("uAccentColor", Color.red(accentColorInt) / 255f, Color.green(accentColorInt) / 255f, Color.blue(accentColorInt) / 255f)
                        canvas.drawRect(0f, 0f, w, h, Paint().apply { this.shader = shader })
                    }
                } else {
                    val maxShift = w * 0.04f * parallaxStrength
                    drawCenterCrop(canvas, bg, w, h, bgZoom * 1.04f, w * bgOffX - tiltX * maxShift, h * bgOffY - tiltY * maxShift, Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))
                }

                val dimming = cfg.optDouble("backgroundDimming", 0.08).toFloat()
                if (dimming > 0f) canvas.drawColor(Color.argb((dimming * 255).toInt(), 0, 0, 0))

                // LAYER 2 & 3: Respect User's Clock Front vs 3D Depth Order!
                val clockInFront = cfg.optBoolean("clockInFront", false)
                if (clockInFront) {
                    drawSubjectCutout(canvas, cfg, w, h, bgZoom, bgOffX, bgOffY, parallaxStrength)
                    drawDepthClockAndDate(canvas, cfg, w, h)
                } else {
                    drawDepthClockAndDate(canvas, cfg, w, h)
                    drawSubjectCutout(canvas, cfg, w, h, bgZoom, bgOffX, bgOffY, parallaxStrength)
                }

                // LAYER 4: Optional Frame Overlay
                drawFrameOverlay(canvas, cfg, w, h)
            } finally {
                if (canvas != null) {
                    try { holder.unlockCanvasAndPost(canvas) } catch (_: Exception) {}
                }
            }
        }

        private fun drawSubjectCutout(canvas: Canvas, cfg: JSONObject, w: Float, h: Float, bgZoom: Float, bgOffX: Float, bgOffY: Float, parallaxStrength: Float) {
            val enableDepth = cfg.optBoolean("enableDepthOcclusion", true)
            val fg = fgBitmap ?: return
            if (!enableDepth) return

            val subjScale = cfg.optDouble("subjectScale", 1.0).toFloat()
            val subjOffX = cfg.optDouble("subjectOffsetX", 0.0).toFloat()
            val subjOffY = cfg.optDouble("subjectOffsetY", 0.0).toFloat()
            val maxShift = w * 0.036f * parallaxStrength
            val totalScale = bgZoom * subjScale * 1.04f
            val totalShiftX = w * (bgOffX + subjOffX) + tiltX * maxShift * 1.25f
            val totalShiftY = h * (bgOffY + subjOffY) + tiltY * maxShift * 1.25f

            val rimIntensity = cfg.optDouble("subjectRimGlowIntensity", 0.22).toFloat()
            if (rimIntensity > 0.04f) {
                val rimColor = cfg.optInt("subjectRimGlowColor", Color.WHITE)
                val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                    colorFilter = PorterDuffColorFilter(rimColor, PorterDuff.Mode.SRC_IN)
                    alpha = (rimIntensity * 110).toInt().coerceIn(0, 140)
                }
                drawCenterCrop(canvas, fg, w, h, totalScale * 1.008f, totalShiftX, totalShiftY, glowPaint)
            }

            val fgPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            val vibrance = cfg.optDouble("subjectVibrance", 1.08).toFloat()
            fgPaint.colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(vibrance) })
            drawCenterCrop(canvas, fg, w, h, totalScale, totalShiftX, totalShiftY, fgPaint)
        }

        private fun drawDepthClockAndDate(canvas: Canvas, cfg: JSONObject, w: Float, h: Float) {
            val now = Date()
            val is24h = cfg.optBoolean("is24HourFormat", false)
            val hourStr = SimpleDateFormat(if (is24h) "HH" else "hh", Locale.getDefault()).format(now)
            val minStr = SimpleDateFormat("mm", Locale.getDefault()).format(now)
            val timeStr = "$hourStr:$minStr"
            val dateFmt = cfg.optString("dateFormat", "EEEE, d MMMM")
            val dateStr = SimpleDateFormat(dateFmt, Locale.getDefault()).format(now).uppercase(Locale.getDefault())

            val layout = cfg.optString("clockLayout", "classicWide")
            val clockScale = cfg.optDouble("clockScale", 1.0).toFloat()
            val offsetX = cfg.optDouble("clockOffsetX", 0.0).toFloat()
            val offsetY = cfg.optDouble("clockOffsetY", 0.14).toFloat()
            val stretchY = cfg.optDouble("clockStretchY", 1.0).toFloat()
            val primaryColor = cfg.optInt("clockPrimaryColor", Color.WHITE)
            val accentColor = cfg.optInt("clockAccentColor", Color.LTGRAY)
            val opacity = (cfg.optDouble("clockOpacity", 0.96) * 255).toInt().coerceIn(0, 255)
            val outlineWidth = cfg.optDouble("clockOutlineWidth", 0.0).toFloat()

            val dateStyle = cfg.optString("dateStyle", "minimalCaps")
            val datePosition = cfg.optString("datePosition", "aboveClock")
            val dateScale = cfg.optDouble("dateScale", 1.0).toFloat()
            val dateColor = cfg.optInt("dateColor", accentColor)

            val cx = w * 0.5f + w * offsetX
            val topY = h * offsetY
            val baseTextSize = w * 0.245f * clockScale

            val clockPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = primaryColor
                alpha = opacity
                textAlign = Paint.Align.CENTER
                textSize = baseTextSize
                typeface = activeTypeface
                setShadowLayer(24f, 0f, 8f, Color.argb(120, 0, 0, 0))
            }

            if (layout == "neonGlow") {
                clockPaint.setShadowLayer(34f, 0f, 0f, accentColor)
            } else if (layout == "gradientLuxury") {
                clockPaint.shader = LinearGradient(0f, -baseTextSize, 0f, 0f, primaryColor, accentColor, Shader.TileMode.CLAMP)
            }

            val isHollow = layout == "hollowOutline"
            val strokeW = if (isHollow || layout == "neonGlow") 7f else outlineWidth * 4f

            fun drawTextStyled(txt: String, x: Float, y: Float, sz: Float, col: Int = primaryColor) {
                clockPaint.textSize = sz
                if (layout != "gradientLuxury") clockPaint.color = col
                clockPaint.alpha = opacity
                if (strokeW > 0.5f) {
                    val sp = Paint(clockPaint).apply {
                        shader = null
                        style = Paint.Style.STROKE
                        strokeWidth = strokeW
                        color = if (isHollow) col else accentColor
                        alpha = 225
                    }
                    canvas.drawText(txt, x, y, sp)
                }
                if (!isHollow) canvas.drawText(txt, x, y, clockPaint)
            }

            // Draw Date if Top Header or Above Clock
            val dateY = when (datePosition) {
                "topHeader" -> h * 0.09f
                "belowClock" -> topY + baseTextSize * (if (layout == "stackedGiant" || layout == "magazineOffset") 1.85f else 1.15f)
                else -> topY
            }
            if (dateStyle != "hidden") {
                drawStyledDate(canvas, dateStr, cx, dateY, w * 0.036f * dateScale, dateColor, dateStyle)
            }

            // Draw Clock Layout
            canvas.save()
            val clockBaseY = topY + baseTextSize * 0.96f
            canvas.translate(cx, clockBaseY)
            canvas.scale(1f, stretchY)

            when (layout) {
                "stackedGiant" -> {
                    drawTextStyled(hourStr, 0f, 0f, baseTextSize * 1.12f, primaryColor)
                    drawTextStyled(minStr, 0f, baseTextSize * 0.96f, baseTextSize * 1.12f, accentColor)
                }
                "magazineOffset" -> {
                    drawTextStyled(hourStr, -w * 0.12f, 0f, baseTextSize * 1.05f, primaryColor)
                    drawTextStyled(minStr, w * 0.12f, baseTextSize * 0.88f, baseTextSize * 1.05f, accentColor)
                }
                "splitFrame" -> {
                    drawTextStyled(hourStr, -w * 0.28f, 0f, baseTextSize * 0.92f, primaryColor)
                    drawTextStyled(minStr, w * 0.28f, 0f, baseTextSize * 0.92f, accentColor)
                }
                "verticalSide" -> {
                    drawTextStyled(hourStr, w * 0.30f, 0f, baseTextSize * 0.72f, primaryColor)
                    drawTextStyled(minStr, w * 0.30f, baseTextSize * 0.78f, baseTextSize * 0.72f, accentColor)
                }
                "glassCard" -> {
                    val tw = clockPaint.measureText(timeStr)
                    val rect = RectF(-tw * 0.5f - w * 0.07f, -baseTextSize * 0.88f, tw * 0.5f + w * 0.07f, baseTextSize * 0.20f)
                    canvas.drawRoundRect(rect, 48f, 48f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(46, 255, 255, 255) })
                    canvas.drawRoundRect(rect, 48f, 48f, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = 3f; color = Color.argb(90, 255, 255, 255) })
                    drawTextStyled(timeStr, 0f, 0f, baseTextSize * 0.92f, primaryColor)
                }
                "swissMinimal" -> {
                    drawTextStyled(timeStr, 0f, 0f, baseTextSize * 0.92f, primaryColor)
                    canvas.drawLine(-w * 0.14f, baseTextSize * 0.18f, w * 0.14f, baseTextSize * 0.18f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = accentColor; strokeWidth = 5f })
                }
                else -> drawTextStyled(timeStr, 0f, 0f, baseTextSize, primaryColor)
            }
            canvas.restore()
        }

        private fun drawStyledDate(canvas: Canvas, text: String, cx: Float, y: Float, size: Float, colorInt: Int, style: String) {
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = colorInt
                textAlign = Paint.Align.CENTER
                textSize = size
                letterSpacing = 0.16f
                typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
                setShadowLayer(10f, 0f, 3f, Color.argb(130, 0, 0, 0))
            }
            val tw = p.measureText(text)
            when (style) {
                "frostedPill" -> {
                    val r = RectF(cx - tw * 0.5f - 28f, y - size * 0.95f, cx + tw * 0.5f + 28f, y + size * 0.35f)
                    canvas.drawRoundRect(r, 40f, 40f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(75, 0, 0, 0) })
                    canvas.drawRoundRect(r, 40f, 40f, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = 2.5f; color = colorInt; alpha = 140 })
                }
                "outlinedTag" -> {
                    val r = RectF(cx - tw * 0.5f - 22f, y - size * 0.95f, cx + tw * 0.5f + 22f, y + size * 0.32f)
                    canvas.drawRect(r, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = 3f; color = colorInt })
                }
                "accentDivider" -> {
                    val lp = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colorInt; strokeWidth = 3f; alpha = 190 }
                    canvas.drawLine(cx - tw * 0.5f - 54f, y - size * 0.35f, cx - tw * 0.5f - 16f, y - size * 0.35f, lp)
                    canvas.drawLine(cx + tw * 0.5f + 16f, y - size * 0.35f, cx + tw * 0.5f + 54f, y - size * 0.35f, lp)
                }
            }
            canvas.drawText(text, cx, y, p)
        }

        private fun drawFrameOverlay(canvas: Canvas, cfg: JSONObject, w: Float, h: Float) {
            val style = cfg.optString("frameStyle", "none")
            if (style == "none") return
            val col = cfg.optInt("frameColor", Color.WHITE)
            val thick = cfg.optDouble("frameThickness", 1.2).toFloat()
            val sw = (4.5f * thick).coerceIn(2f, 16f)

            when (style) {
                "hairlineMuseum" -> {
                    val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = sw; color = col; alpha = 200 }
                    canvas.drawRoundRect(RectF(36f, 36f, w - 36f, h - 36f), 54f, 54f, p)
                }
                "doubleGallery" -> {
                    val p1 = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = sw; color = col; alpha = 210 }
                    val p2 = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = sw * 0.6f; color = col; alpha = 120 }
                    canvas.drawRoundRect(RectF(30f, 30f, w - 30f, h - 30f), 58f, 58f, p1)
                    canvas.drawRoundRect(RectF(52f, 52f, w - 52f, h - 52f), 42f, 42f, p2)
                }
                "frostedBezel" -> {
                    val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = 28f * thick; color = col; alpha = 56 }
                    canvas.drawRoundRect(RectF(16f, 16f, w - 16f, h - 16f), 64f, 64f, p)
                }
                "neonOledEdge" -> {
                    val glow = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = sw * 3.2f; color = col; alpha = 210; maskFilter = BlurMaskFilter(22f, BlurMaskFilter.Blur.NORMAL) }
                    val core = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = sw; color = Color.WHITE; alpha = 235 }
                    val r = RectF(20f, 20f, w - 20f, h - 20f)
                    canvas.drawRoundRect(r, 64f, 64f, glow)
                    canvas.drawRoundRect(r, 64f, 64f, core)
                }
                "cornerViewfinder" -> {
                    val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = sw * 1.4f; strokeCap = Paint.Cap.ROUND; color = col; alpha = 215 }
                    val pad = 48f; val len = 72f
                    canvas.drawLine(pad, pad, pad + len, pad, p); canvas.drawLine(pad, pad, pad, pad + len, p)
                    canvas.drawLine(w - pad, pad, w - pad - len, pad, p); canvas.drawLine(w - pad, pad, w - pad, pad + len, p)
                    canvas.drawLine(pad, h - pad, pad + len, h - pad, p); canvas.drawLine(pad, h - pad, pad, h - pad - len, p)
                    canvas.drawLine(w - pad, h - pad, w - pad - len, h - pad, p); canvas.drawLine(w - pad, h - pad, w - pad, h - pad - len, p)
                }
                "polaroidCard" -> {
                    val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE; strokeWidth = 42f * thick; color = col; alpha = 230 }
                    canvas.drawRect(0f, 0f, w, h, p)
                    canvas.drawRect(0f, h - 110f, w, h, Paint().apply { color = col; alpha = 230 })
                }
                "cinemaVignette" -> {
                    val p = Paint().apply {
                        shader = RadialGradient(w * 0.5f, h * 0.5f, max(w, h) * 0.72f, intArrayOf(Color.TRANSPARENT, Color.argb(145, 0, 0, 0)), floatArrayOf(0.55f, 1.0f), Shader.TileMode.CLAMP)
                    }
                    canvas.drawRect(0f, 0f, w, h, p)
                }
            }
        }

        private fun drawCenterCrop(canvas: Canvas, bitmap: Bitmap, destW: Float, destH: Float, scaleExtra: Float, shiftX: Float, shiftY: Float, paint: Paint) {
            val scale = max(destW / bitmap.width, destH / bitmap.height) * scaleExtra
            val drawW = bitmap.width * scale
            val drawH = bitmap.height * scale
            val left = (destW - drawW) * 0.5f + shiftX
            val top = (destH - drawH) * 0.5f + shiftY
            val matrix = Matrix().apply { postScale(scale, scale); postTranslate(left, top) }
            canvas.drawBitmap(bitmap, matrix, paint)
        }
    }
}
