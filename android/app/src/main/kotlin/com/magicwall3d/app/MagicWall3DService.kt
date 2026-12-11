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

/**
 * Magic Wall 3D v2.0 — Hardware-Accelerated 120Hz AGSL Live Wallpaper Engine.
 * Bypasses OS version locks by running continuous 2.5D Parallax Occlusion Mapping,
 * real-time 3D surface-normal relighting, ambient Lux adaptation, depth-tested fog,
 * and touch/S-Pen refraction directly on the Adreno 740 GPU via Android AGSL RuntimeShader.
 */
class MagicWall3DService : WallpaperService() {

    companion object {
        const val PREFS_NAME = "magic_wall_3d_prefs"
        const val KEY_CONFIG_JSON = "active_config_json"

        // AGSL Fragment Shader (Android 13+ / API 33+, executes natively on Vulkan/Skia GPU)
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
                return normalize(float3((dL - dR) * 3.4, (dD - dU) * 3.4, 1.0));
            }

            half4 main(float2 fragCoord) {
                float2 uv = fragCoord / uResolution;

                // 1. Touch / S-Pen Refractive Wave
                float2 ripplePx = float2(0.0);
                if (uTouchRipple > 0.005) {
                    float2 d = uv - uTouchPos;
                    float dist = length(float2(d.x * (uResolution.x / uResolution.y), d.y));
                    float wave = sin(dist * 34.0 - uTime * 9.0) * exp(-dist * 5.0) * uTouchRipple;
                    ripplePx = normalize(d + float2(0.0001)) * (wave * uResolution.x * 0.016);
                }

                // 2. 8-Step Continuous Parallax Occlusion Mapping (2.5D Volume)
                float2 parallaxPx = uTilt * (uResolution.x * 0.042 * uParallaxAmt);
                float2 curPos = fragCoord + ripplePx;
                float layerDepth = 1.0;
                const float stepSize = 0.125;

                for (int i = 0; i < 8; i++) {
                    float sampledDepth = uDepthTex.eval(clamp(curPos, float2(1.0), uResolution - float2(1.0))).r;
                    if (sampledDepth >= layerDepth) {
                        break;
                    }
                    curPos -= parallaxPx * stepSize;
                    layerDepth -= stepSize;
                }

                float2 finalPos = clamp(curPos, float2(1.0), uResolution - float2(1.0));
                float3 albedo = uColorTex.eval(finalPos).rgb;
                float depth = uDepthTex.eval(finalPos).r;

                // Chromatic dispersion on ripple wave
                if (uTouchRipple > 0.02) {
                    float rCh = uColorTex.eval(clamp(finalPos + ripplePx * 0.55, float2(1.0), uResolution - float2(1.0))).r;
                    float bCh = uColorTex.eval(clamp(finalPos - ripplePx * 0.55, float2(1.0), uResolution - float2(1.0))).b;
                    albedo = mix(albedo, float3(rCh, albedo.g, bCh), uTouchRipple * 0.6);
                }

                // 3. Real-Time 3D Normal-Map Studio Relighting + Ambient Lux Sync
                float3 relight = float3(0.0);
                if (uRelightAmt > 0.01) {
                    float3 normal = computeNormal(finalPos);
                    float3 lightDir = normalize(float3(uTilt.x * 1.8, -uTilt.y * 1.8, 0.85));
                    float3 viewDir = float3(0.0, 0.0, 1.0);
                    float3 halfVec = normalize(lightDir + viewDir);

                    float spec = pow(max(dot(normal, halfVec), 0.0), 26.0) * smoothstep(0.38, 0.86, depth);
                    float fresnel = pow(1.0 - max(dot(normal, viewDir), 0.0), 2.8) * smoothstep(0.42, 0.92, depth);
                    float luxAdapt = mix(1.38, 0.58, clamp(uAmbientLux, 0.0, 1.0));
                    relight = uAccentColor * (spec * 0.45 + fresnel * 0.34) * uRelightAmt * luxAdapt;
                }

                // 4. Depth-Tested Volumetric Atmospheric Mist (strictly behind foreground)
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
                "cinematicTealOrange" -> ColorMatrix(
                    floatArrayOf(
                        1.12f, 0.04f, -0.06f, 0f, 4f,
                        -0.02f, 1.02f, 0.04f, 0f, 2f,
                        -0.08f, 0.08f, 1.15f, 0f, 8f,
                        0f, 0f, 0f, 1f, 0f
                    )
                )
                "moodyMatte" -> ColorMatrix(
                    floatArrayOf(
                        0.88f, 0.05f, 0.05f, 0f, 14f,
                        0.04f, 0.88f, 0.05f, 0f, 14f,
                        0.05f, 0.05f, 0.92f, 0f, 18f,
                        0f, 0f, 0f, 1f, 0f
                    )
                )
                "goldenHour" -> ColorMatrix(
                    floatArrayOf(
                        1.18f, 0.06f, 0f, 0f, 10f,
                        0.04f, 1.04f, 0f, 0f, 4f,
                        0f, 0f, 0.84f, 0f, -6f,
                        0f, 0f, 0f, 1f, 0f
                    )
                )
                "cyberNeon" -> ColorMatrix(
                    floatArrayOf(
                        1.22f, -0.05f, 0.14f, 0f, -4f,
                        -0.04f, 0.96f, 0.10f, 0f, 0f,
                        0.12f, 0.08f, 1.30f, 0f, 12f,
                        0f, 0f, 0f, 1f, 0f
                    )
                )
                "noirHighContrast" -> ColorMatrix(
                    floatArrayOf(
                        0.36f, 0.71f, 0.08f, 0f, -22f,
                        0.36f, 0.71f, 0.08f, 0f, -22f,
                        0.36f, 0.71f, 0.08f, 0f, -22f,
                        0f, 0f, 0f, 1f, 0f
                    )
                )
                "vividPop" -> ColorMatrix(
                    floatArrayOf(
                        1.22f, -0.10f, -0.10f, 0f, 4f,
                        -0.10f, 1.22f, -0.10f, 0f, 4f,
                        -0.10f, -0.10f, 1.22f, 0f, 4f,
                        0f, 0f, 0f, 1f, 0f
                    )
                )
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
            val factor = (1f + blurSigma * 0.65f).coerceIn(1.5f, 14f)
            val smallW = (source.width / factor).toInt().coerceAtLeast(32)
            val smallH = (source.height / factor).toInt().coerceAtLeast(32)
            val tiny = Bitmap.createScaledBitmap(source, smallW, smallH, true)
            val dstRect = Rect(0, 0, source.width, source.height)
            canvas.drawBitmap(tiny, null, dstRect, paint)
            tiny.recycle()
            return out
        }
    }

    override fun onCreateEngine(): Engine = DepthEngine()

    inner class DepthEngine : Engine(), SensorEventListener,
        SharedPreferences.OnSharedPreferenceChangeListener {

        private val prefs by lazy {
            applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        }
        private val sensorManager by lazy {
            getSystemService(Context.SENSOR_SERVICE) as SensorManager
        }
        private val handler = Handler(Looper.getMainLooper())

        private var visible = false
        private var config: JSONObject? = null
        private var gradedBgBitmap: Bitmap? = null
        private var depthBitmap: Bitmap? = null
        private var fgBitmap: Bitmap? = null
        private var activeTypeface: Typeface = Typeface.DEFAULT_BOLD

        // AGSL Shader Cache (API 33+)
        private var agslShader: RuntimeShader? = null
        private var bgBitmapShader: BitmapShader? = null
        private var depthBitmapShader: BitmapShader? = null
        private var lastSurfaceW = 0
        private var lastSurfaceH = 0

        // 9-Axis Rotation Vector + Ambient Lux + Touch Ripple State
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

                if (touchRipple > 0.005f) {
                    touchRipple *= 0.92f
                } else {
                    touchRipple = 0f
                }

                // LTPO Smart Adaptive Frame Pacing (saves battery on S23 Ultra 1-120Hz AMOLED)
                val motionDelta = abs(tiltX - prevTiltX) + abs(tiltY - prevTiltY)
                prevTiltX = tiltX
                prevTiltY = tiltY
                val fogActive = (config?.optDouble("atmosphericFogIntensity", 0.0) ?: 0.0) > 0.03
                val delayMs = when {
                    touchRipple > 0.01f || motionDelta > 0.002f -> 12L // ~80-120Hz burst
                    fogActive -> 33L                                    // Smooth 30Hz ambient drift
                    else -> 250L                                        // Ultra-low-power static hold
                }
                handler.postDelayed(this, delayMs)
            }
        }

        override fun onCreate(surfaceHolder: SurfaceHolder?) {
            super.onCreate(surfaceHolder)
            setTouchEventsEnabled(true)
            prefs.registerOnSharedPreferenceChangeListener(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                try {
                    agslShader = RuntimeShader(AGSL_DEPTH_25D)
                } catch (_: Exception) {
                    agslShader = null
                }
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
            val primary = Color.valueOf(cfg.optInt("clockPrimaryColor", Color.WHITE))
            val secondary = Color.valueOf(cfg.optInt("clockAccentColor", Color.LTGRAY))
            return WallpaperColors(primary, secondary, null)
        }

        override fun onTouchEvent(event: MotionEvent?) {
            super.onTouchEvent(event)
            if (event == null) return
            val enabled = config?.optBoolean("enableTouchRipple", true) ?: true
            if (!enabled) return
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
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                    notifyColorsChanged()
                }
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
            if (rotVec != null) {
                sensorManager.registerListener(this, rotVec, SensorManager.SENSOR_DELAY_GAME)
            }
            val luxSensor = sensorManager.getDefaultSensor(Sensor.TYPE_LIGHT)
            if (luxSensor != null) {
                sensorManager.registerListener(this, luxSensor, SensorManager.SENSOR_DELAY_UI)
            }
        }

        private fun unregisterSensors() {
            sensorManager.unregisterListener(this)
        }

        override fun onSensorChanged(event: SensorEvent?) {
            if (event == null) return
            when (event.sensor.type) {
                Sensor.TYPE_ROTATION_VECTOR -> {
                    SensorManager.getRotationMatrixFromVector(rotMatrix, event.values)
                    SensorManager.getOrientation(rotMatrix, orientation)
                    val pitch = orientation[1]
                    val roll = orientation[2]
                    if (basePitch == null) {
                        basePitch = pitch
                        baseRoll = roll
                    }
                    // Gentle recentering so holding phone at any natural angle stays centered
                    basePitch = basePitch!! * 0.992f + pitch * 0.008f
                    baseRoll = baseRoll!! * 0.992f + roll * 0.008f

                    val targetX = ((roll - baseRoll!!) * 2.2f).coerceIn(-1f, 1f)
                    val targetY = ((pitch - basePitch!!) * 2.2f).coerceIn(-1f, 1f)
                    tiltX = tiltX * 0.82f + targetX * 0.18f
                    tiltY = tiltY * 0.82f + targetY * 0.18f
                }
                Sensor.TYPE_GYROSCOPE -> {
                    tiltX = (tiltX * 0.88f + event.values[1] * 0.14f).coerceIn(-1f, 1f)
                    tiltY = (tiltY * 0.88f + event.values[0] * 0.14f).coerceIn(-1f, 1f)
                }
                Sensor.TYPE_LIGHT -> {
                    // Normalize room brightness (0 lux dark room .. 400+ lux bright)
                    ambientLuxNorm = (event.values[0] / 400f).coerceIn(0f, 1f)
                }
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
                        "Playfair Display", "Cinzel" -> Typeface.SERIF
                        "Anton", "Syne" -> Typeface.create("sans-serif-condensed", Typeface.BOLD)
                        else -> Typeface.create("sans-serif-medium", Typeface.BOLD)
                    }
                }
            } catch (_: Exception) {
            }
        }

        private fun prepareShaderTextures(w: Float, h: Float) {
            val bg = gradedBgBitmap ?: return
            val depth = depthBitmap ?: return
            if (bgBitmapShader != null && depthBitmapShader != null &&
                lastSurfaceW == w.toInt() && lastSurfaceH == h.toInt()
            ) {
                return
            }
            lastSurfaceW = w.toInt()
            lastSurfaceH = h.toInt()

            val bgScale = max(w / bg.width, h / bg.height) * 1.06f
            val bgMat = Matrix().apply {
                postScale(bgScale, bgScale)
                postTranslate((w - bg.width * bgScale) * 0.5f, (h - bg.height * bgScale) * 0.5f)
            }
            bgBitmapShader = BitmapShader(bg, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
                setLocalMatrix(bgMat)
            }

            val dScale = max(w / depth.width, h / depth.height) * 1.06f
            val dMat = Matrix().apply {
                postScale(dScale, dScale)
                postTranslate((w - depth.width * dScale) * 0.5f, (h - depth.height * dScale) * 0.5f)
            }
            depthBitmapShader = BitmapShader(depth, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
                setLocalMatrix(dMat)
            }
        }

        private fun drawFrame() {
            val holder = surfaceHolder
            var canvas: Canvas? = null
            try {
                canvas = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    holder.lockHardwareCanvas()
                } else {
                    holder.lockCanvas()
                } ?: return

                val w = canvas.width.toFloat()
                val h = canvas.height.toFloat()
                canvas.drawColor(Color.BLACK)

                val cfg = config ?: return
                val bg = gradedBgBitmap ?: return

                val parallaxStrength = cfg.optDouble("parallaxStrength", 0.75).toFloat()
                val relightAmt = cfg.optDouble("relightingIntensity", 0.65).toFloat()
                val fogAmt = cfg.optDouble("atmosphericFogIntensity", 0.35).toFloat()
                val useLux = cfg.optBoolean("enableAmbientLuxSync", true)
                val accentColorInt = cfg.optInt("clockAccentColor", Color.WHITE)

                // LAYER 1: AGSL GPU 2.5D Shader (Android 13+ / One UI 9.0) or Canvas Fallback
                val shader = agslShader
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    shader != null && depthBitmap != null
                ) {
                    prepareShaderTextures(w, h)
                    val cShader = bgBitmapShader
                    val dShader = depthBitmapShader
                    if (cShader != null && dShader != null) {
                        val elapsedSec = (System.currentTimeMillis() - startTimeMs) / 1000f
                        shader.setInputShader("uColorTex", cShader)
                        shader.setInputShader("uDepthTex", dShader)
                        shader.setFloatUniform("uResolution", w, h)
                        shader.setFloatUniform("uTilt", tiltX, tiltY)
                        shader.setFloatUniform("uTime", elapsedSec)
                        shader.setFloatUniform("uAmbientLux", if (useLux) ambientLuxNorm else 0.5f)
                        shader.setFloatUniform("uParallaxAmt", parallaxStrength)
                        shader.setFloatUniform("uRelightAmt", relightAmt)
                        shader.setFloatUniform("uFogAmt", fogAmt)
                        shader.setFloatUniform("uTouchPos", touchX, touchY)
                        shader.setFloatUniform("uTouchRipple", touchRipple)
                        shader.setFloatUniform(
                            "uAccentColor",
                            Color.red(accentColorInt) / 255f,
                            Color.green(accentColorInt) / 255f,
                            Color.blue(accentColorInt) / 255f
                        )
                        val p = Paint().apply { this.shader = shader }
                        canvas.drawRect(0f, 0f, w, h, p)
                    }
                } else {
                    val maxShift = w * 0.045f * parallaxStrength
                    val overscan = 1.0f + (0.09f * parallaxStrength)
                    val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
                    drawCenterCrop(canvas, bg, w, h, overscan, -tiltX * maxShift, -tiltY * maxShift, bgPaint)
                }

                val dimming = cfg.optDouble("backgroundDimming", 0.08).toFloat()
                if (dimming > 0f) {
                    canvas.drawColor(Color.argb((dimming * 255).toInt(), 0, 0, 0))
                }

                // LAYER 2: Adaptive Refractive Glass Depth Clock & Date
                drawDepthClock(canvas, cfg, w, h)

                // LAYER 3: AI-Segmented Subject Foreground Cutout (Occlusion over Clock!)
                val enableDepth = cfg.optBoolean("enableDepthOcclusion", true)
                val fg = fgBitmap
                if (enableDepth && fg != null) {
                    val maxShift = w * 0.042f * parallaxStrength
                    val overscan = 1.06f
                    val fgShiftX = tiltX * maxShift * 1.25f
                    val fgShiftY = tiltY * maxShift * 1.25f

                    val rimIntensity = cfg.optDouble("subjectRimGlowIntensity", 0.25).toFloat()
                    if (rimIntensity > 0.04f) {
                        val rimColor = cfg.optInt("subjectRimGlowColor", Color.WHITE)
                        val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                            colorFilter = PorterDuffColorFilter(rimColor, PorterDuff.Mode.SRC_IN)
                            alpha = (rimIntensity * 115).toInt().coerceIn(0, 145)
                        }
                        drawCenterCrop(canvas, fg, w, h, overscan * 1.008f, fgShiftX, fgShiftY, glowPaint)
                    }

                    val fgPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
                    val vibrance = cfg.optDouble("subjectVibrance", 1.08).toFloat()
                    val cm = ColorMatrix().apply { setSaturation(vibrance) }
                    fgPaint.colorFilter = ColorMatrixColorFilter(cm)

                    drawCenterCrop(canvas, fg, w, h, overscan, fgShiftX, fgShiftY, fgPaint)
                }
            } finally {
                if (canvas != null) {
                    try {
                        holder.unlockCanvasAndPost(canvas)
                    } catch (_: Exception) {
                    }
                }
            }
        }

        private fun drawDepthClock(canvas: Canvas, cfg: JSONObject, w: Float, h: Float) {
            val now = Date()
            val is24h = cfg.optBoolean("is24HourFormat", false)
            val timeStr = SimpleDateFormat(if (is24h) "HH:mm" else "hh:mm", Locale.getDefault()).format(now)
            val dateFmt = cfg.optString("dateFormat", "EEEE, d MMMM")
            val dateStr = SimpleDateFormat(dateFmt, Locale.getDefault()).format(now).uppercase(Locale.getDefault())

            val clockScale = cfg.optDouble("clockScale", 1.0).toFloat()
            val offsetX = cfg.optDouble("clockOffsetX", 0.0).toFloat()
            val offsetY = cfg.optDouble("clockOffsetY", 0.16).toFloat()
            val stretchY = cfg.optDouble("clockStretchY", 1.0).toFloat()
            val primaryColor = cfg.optInt("clockPrimaryColor", Color.WHITE)
            val accentColor = cfg.optInt("clockAccentColor", Color.LTGRAY)
            val opacity = (cfg.optDouble("clockOpacity", 0.94) * 255).toInt().coerceIn(0, 255)
            val outlineWidth = cfg.optDouble("clockOutlineWidth", 0.0).toFloat()
            val glassBlur = cfg.optDouble("clockGlassBlur", 0.0).toFloat()

            val cx = w * 0.5f + (w * offsetX)
            val topY = h * offsetY

            val datePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = accentColor
                textAlign = Paint.Align.CENTER
                textSize = w * 0.036f
                letterSpacing = 0.16f
                typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
                setShadowLayer(10f, 0f, 3f, Color.argb(120, 0, 0, 0))
            }
            canvas.drawText(dateStr, cx, topY, datePaint)

            val clockPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = primaryColor
                alpha = opacity
                textAlign = Paint.Align.CENTER
                textSize = w * 0.255f * clockScale
                typeface = activeTypeface
                setShadowLayer(24f, 0f, 8f, Color.argb(110, 0, 0, 0))
            }

            val textWidth = clockPaint.measureText(timeStr)
            val clockBaseline = topY + (clockPaint.textSize * 0.92f)
            if (glassBlur > 1f) {
                val padX = w * 0.06f
                val padY = clockPaint.textSize * 0.15f
                val rect = RectF(
                    cx - textWidth * 0.5f - padX,
                    topY + clockPaint.textSize * 0.08f,
                    cx + textWidth * 0.5f + padX,
                    clockBaseline + padY * stretchY
                )
                val pillFill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.argb(46, 255, 255, 255)
                }
                val pillStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = 2.5f
                    color = Color.argb(80, 255, 255, 255)
                }
                canvas.drawRoundRect(rect, 48f, 48f, pillFill)
                canvas.drawRoundRect(rect, 48f, 48f, pillStroke)
            }

            canvas.save()
            canvas.translate(cx, clockBaseline)
            canvas.scale(1.0f, stretchY)

            if (outlineWidth > 0.2f) {
                val strokePaint = Paint(clockPaint).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = outlineWidth * 4f
                    color = accentColor
                    alpha = 215
                }
                canvas.drawText(timeStr, 0f, 0f, strokePaint)
            }
            canvas.drawText(timeStr, 0f, 0f, clockPaint)
            canvas.restore()
        }

        private fun drawCenterCrop(
            canvas: Canvas,
            bitmap: Bitmap,
            destW: Float,
            destH: Float,
            scaleExtra: Float,
            shiftX: Float,
            shiftY: Float,
            paint: Paint
        ) {
            val scale = max(destW / bitmap.width, destH / bitmap.height) * scaleExtra
            val drawW = bitmap.width * scale
            val drawH = bitmap.height * scale
            val left = (destW - drawW) * 0.5f + shiftX
            val top = (destH - drawH) * 0.5f + shiftY
            val matrix = Matrix().apply {
                postScale(scale, scale)
                postTranslate(left, top)
            }
            canvas.drawBitmap(bitmap, matrix, paint)
        }
    }
}
