import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../models/depth_wallpaper_config.dart';
import '../services/native_depth_bridge.dart';

class DepthCanvasPreview extends StatefulWidget {
  final DepthWallpaperConfig config;
  final ValueChanged<Offset> onClockDragDelta;

  const DepthCanvasPreview({
    super.key,
    required this.config,
    required this.onClockDragDelta,
  });

  @override
  State<DepthCanvasPreview> createState() => _DepthCanvasPreviewState();
}

class _DepthCanvasPreviewState extends State<DepthCanvasPreview>
    with SingleTickerProviderStateMixin {
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  Timer? _clockTimer;
  Timer? _luxTimer;
  late final Ticker _ticker;

  DateTime _now = DateTime.now();
  double _elapsedSec = 0.0;
  double _tiltX = 0.0;
  double _tiltY = 0.0;
  double _ambientLux = 0.5;
  Offset _touchNorm = const Offset(0.5, 0.5);
  double _touchRipple = 0.0;

  ui.FragmentProgram? _program;
  ui.Image? _colorImage;
  ui.Image? _depthImage;
  String _loadedImagePath = '';
  String _loadedDepthPath = '';

  @override
  void initState() {
    super.initState();
    _initShader();
    _loadTextures();

    _ticker = createTicker((elapsed) {
      if (!mounted) return;
      setState(() {
        _elapsedSec = elapsed.inMilliseconds / 1000.0;
        if (_touchRipple > 0.004) {
          _touchRipple *= 0.94;
        } else {
          _touchRipple = 0.0;
        }
      });
    })..start();

    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });

    _luxTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!widget.config.enableAmbientLuxSync) return;
      final lux = await NativeDepthBridge.getAmbientLuxNormalized();
      if (mounted) setState(() => _ambientLux = lux);
    });

    _gyroSub = gyroscopeEventStream().listen((event) {
      if (!mounted) return;
      _tiltX = (_tiltX * 0.88 + event.y * 0.15).clamp(-1.0, 1.0);
      _tiltY = (_tiltY * 0.88 + event.x * 0.15).clamp(-1.0, 1.0);
    }, onError: (_) {});
  }

  @override
  void didUpdateWidget(covariant DepthCanvasPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.originalImagePath != widget.config.originalImagePath ||
        oldWidget.config.depthMapPath != widget.config.depthMapPath) {
      _loadTextures();
    }
  }

  Future<void> _initShader() async {
    try {
      final prog =
          await ui.FragmentProgram.fromAsset('shaders/magic_depth_25d.frag');
      if (mounted) setState(() => _program = prog);
    } catch (_) {
      // Fallback safely to multi-layer Flutter renderer if shader unavailable
    }
  }

  Future<void> _loadTextures() async {
    final cPath = widget.config.originalImagePath;
    final dPath = widget.config.depthMapPath;
    if (cPath == _loadedImagePath && dPath == _loadedDepthPath) return;

    try {
      if (cPath.isNotEmpty && File(cPath).existsSync()) {
        final bytes = await File(cPath).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1080);
        final frame = await codec.getNextFrame();
        _colorImage?.dispose();
        _colorImage = frame.image;
        _loadedImagePath = cPath;
      }
      if (dPath.isNotEmpty && File(dPath).existsSync()) {
        final bytes = await File(dPath).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 720);
        final frame = await codec.getNextFrame();
        _depthImage?.dispose();
        _depthImage = frame.image;
        _loadedDepthPath = dPath;
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker.dispose();
    _gyroSub?.cancel();
    _clockTimer?.cancel();
    _luxTimer?.cancel();
    _colorImage?.dispose();
    _depthImage?.dispose();
    super.dispose();
  }

  TextStyle _resolveClockTextStyle(double fontSize, Color color) {
    final cfg = widget.config;
    if (cfg.clockPreset == ClockStylePreset.customTtf &&
        cfg.customFontPath != null) {
      return TextStyle(
        fontFamily: 'CustomUserFont',
        fontSize: fontSize,
        color: color,
        letterSpacing: cfg.clockLetterSpacing,
        height: 0.92,
      );
    }
    switch (cfg.fontFamily) {
      case 'Playfair Display':
        return GoogleFonts.playfairDisplay(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: cfg.clockLetterSpacing,
          height: 0.92,
        );
      case 'Cinzel':
        return GoogleFonts.cinzel(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: cfg.clockLetterSpacing,
          height: 0.94,
        );
      case 'Outfit':
        return GoogleFonts.outfit(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: cfg.clockLetterSpacing,
          height: 0.90,
        );
      case 'Anton':
        return GoogleFonts.anton(
          fontSize: fontSize,
          color: color,
          letterSpacing: cfg.clockLetterSpacing,
          height: 0.90,
        );
      case 'Syne':
        return GoogleFonts.syne(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: cfg.clockLetterSpacing,
          height: 0.90,
        );
      case 'Space Grotesk':
      default:
        return GoogleFonts.spaceGrotesk(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: cfg.clockLetterSpacing,
          height: 0.92,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config;
    final parallaxPx = 22.0 * cfg.parallaxStrength;
    final fgShift =
        Offset(_tiltX * parallaxPx * 1.35, _tiltY * parallaxPx * 1.35);

    final timeString = cfg.is24HourFormat
        ? DateFormat('HH:mm').format(_now)
        : DateFormat('hh:mm').format(_now);
    final dateString = DateFormat(cfg.dateFormat).format(_now).toUpperCase();

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final baseFontSize = (w * 0.255) * cfg.clockScale;

        final useGpuShader =
            _program != null && _colorImage != null && _depthImage != null;

        return ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: GestureDetector(
            onTapDown: (details) {
              if (!cfg.enableTouchRipple) return;
              setState(() {
                _touchNorm = Offset(
                  (details.localPosition.dx / w).clamp(0.0, 1.0),
                  (details.localPosition.dy / h).clamp(0.0, 1.0),
                );
                _touchRipple = 1.0;
              });
            },
            onPanUpdate: (details) {
              widget.onClockDragDelta(
                Offset(details.delta.dx / w, details.delta.dy / h),
              );
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // LAYER 1: 2.5D Impeller GPU Shader (POM + Normal Relighting + Volumetric Mist)
                ColorFiltered(
                  colorFilter: ColorFilter.matrix(
                    SplitGradingLuts.matrixFor(cfg.backgroundLut),
                  ),
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: cfg.backgroundBlurSigma,
                      sigmaY: cfg.backgroundBlurSigma,
                    ),
                    child: useGpuShader
                        ? CustomPaint(
                            painter: _ImpellerDepth25DPainter(
                              program: _program!,
                              colorImage: _colorImage!,
                              depthImage: _depthImage!,
                              tilt: Offset(_tiltX, _tiltY),
                              time: _elapsedSec,
                              ambientLux:
                                  cfg.enableAmbientLuxSync ? _ambientLux : 0.5,
                              parallaxAmt: cfg.parallaxStrength,
                              relightAmt: cfg.relightingIntensity,
                              fogAmt: cfg.atmosphericFogIntensity,
                              touchNorm: _touchNorm,
                              touchRipple:
                                  cfg.enableTouchRipple ? _touchRipple : 0.0,
                              accentColor: Color(cfg.clockAccentColor),
                            ),
                          )
                        : Image.file(
                            File(cfg.originalImagePath),
                            fit: BoxFit.cover,
                          ),
                  ),
                ),

                if (cfg.backgroundDimming > 0)
                  Container(
                    color: Colors.black.withValues(alpha: cfg.backgroundDimming),
                  ),

                // LAYER 2: Adaptive Refractive Glass Clock & Date Midplane
                Positioned(
                  left: 0,
                  right: 0,
                  top: h * cfg.clockOffsetY,
                  child: Transform.translate(
                    offset: Offset(w * cfg.clockOffsetX, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          dateString,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: (w * 0.036).clamp(11.0, 18.0),
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2.2,
                            color: Color(cfg.clockAccentColor)
                                .withValues(alpha: 0.92),
                            shadows: [
                              Shadow(
                                blurRadius: 8,
                                color: Colors.black.withValues(alpha: 0.45),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Transform.scale(
                          scaleY: cfg.clockStretchY,
                          child: _buildClockTypography(timeString, baseFontSize),
                        ),
                      ],
                    ),
                  ),
                ),

                // LAYER 3: AI-Segmented Subject Foreground Cutout (Crisp Depth Occlusion)
                if (cfg.enableDepthOcclusion &&
                    cfg.foregroundCutoutPath.isNotEmpty)
                  IgnorePointer(
                    child: Transform.scale(
                      scale: 1.0 + (0.08 * cfg.parallaxStrength),
                      child: Transform.translate(
                        offset: fgShift,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (cfg.subjectRimGlowIntensity > 0.02)
                              ImageFiltered(
                                imageFilter: ui.ImageFilter.blur(
                                  sigmaX: 12 * cfg.subjectRimGlowIntensity,
                                  sigmaY: 12 * cfg.subjectRimGlowIntensity,
                                ),
                                child: ColorFiltered(
                                  colorFilter: ColorFilter.mode(
                                    Color(cfg.subjectRimGlowColor).withValues(
                                      alpha: 0.48 * cfg.subjectRimGlowIntensity,
                                    ),
                                    BlendMode.srcIn,
                                  ),
                                  child: Image.file(
                                    File(cfg.foregroundCutoutPath),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ColorFiltered(
                              colorFilter: ColorFilter.matrix(
                                _subjectColorMatrix(
                                  cfg.subjectVibrance,
                                  cfg.subjectExposure,
                                ),
                              ),
                              child: Image.file(
                                File(cfg.foregroundCutoutPath),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Top One UI 9.0 Preview Status Pill
                Positioned(
                  top: 12,
                  left: 18,
                  right: 18,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Icon(Icons.lock_outline,
                          size: 14, color: Colors.white70),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${cfg.detectedArchetype} • ${useGpuShader ? "2.5D GPU" : "Depth"}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white70,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(Icons.battery_5_bar,
                          size: 16, color: Colors.white70),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildClockTypography(String timeString, double fontSize) {
    final cfg = widget.config;
    final fillColor =
        Color(cfg.clockPrimaryColor).withValues(alpha: cfg.clockOpacity);

    final baseStyle = _resolveClockTextStyle(fontSize, fillColor).copyWith(
      shadows: cfg.clockShadowStrength > 0
          ? [
              Shadow(
                blurRadius: 24 * cfg.clockShadowStrength,
                offset: const Offset(0, 6),
                color: Colors.black
                    .withValues(alpha: 0.55 * cfg.clockShadowStrength),
              ),
            ]
          : null,
    );

    final textStack = Stack(
      alignment: Alignment.center,
      children: [
        if (cfg.clockOutlineWidth > 0)
          Text(
            timeString,
            style: _resolveClockTextStyle(fontSize, fillColor).copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = cfg.clockOutlineWidth * 2.2
                ..color = Color(cfg.clockAccentColor).withValues(alpha: 0.85),
            ),
          ),
        Text(timeString, style: baseStyle),
      ],
    );

    if (cfg.clockPreset == ClockStylePreset.frostedGlass &&
        cfg.clockGlassBlur > 0) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: cfg.clockGlassBlur,
            sigmaY: cfg.clockGlassBlur,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.24),
                width: 1.0,
              ),
            ),
            child: textStack,
          ),
        ),
      );
    }

    return textStack;
  }

  List<double> _subjectColorMatrix(double vibrance, double exposure) {
    final inv = 1.0 - vibrance;
    final r = 0.213 * inv;
    final g = 0.715 * inv;
    final b = 0.072 * inv;
    final shift = exposure * 255.0;
    return [
      r + vibrance, g, b, 0, shift,
      r, g + vibrance, b, 0, shift,
      r, g, b + vibrance, 0, shift,
      0, 0, 0, 1, 0,
    ];
  }
}

class _ImpellerDepth25DPainter extends CustomPainter {
  final ui.FragmentProgram program;
  final ui.Image colorImage;
  final ui.Image depthImage;
  final Offset tilt;
  final double time;
  final double ambientLux;
  final double parallaxAmt;
  final double relightAmt;
  final double fogAmt;
  final Offset touchNorm;
  final double touchRipple;
  final Color accentColor;

  _ImpellerDepth25DPainter({
    required this.program,
    required this.colorImage,
    required this.depthImage,
    required this.tilt,
    required this.time,
    required this.ambientLux,
    required this.parallaxAmt,
    required this.relightAmt,
    required this.fogAmt,
    required this.touchNorm,
    required this.touchRipple,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    // Float uniforms in exact declaration order
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, tilt.dx);
    shader.setFloat(3, tilt.dy);
    shader.setFloat(4, time);
    shader.setFloat(5, ambientLux);
    shader.setFloat(6, parallaxAmt);
    shader.setFloat(7, relightAmt);
    shader.setFloat(8, fogAmt);
    shader.setFloat(9, touchNorm.dx);
    shader.setFloat(10, touchNorm.dy);
    shader.setFloat(11, touchRipple);
    shader.setFloat(12, accentColor.r);
    shader.setFloat(13, accentColor.g);
    shader.setFloat(14, accentColor.b);

    shader.setImageSampler(0, colorImage);
    shader.setImageSampler(1, depthImage);

    final paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _ImpellerDepth25DPainter oldDelegate) => true;
}
