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

enum CanvasDragTarget { clock, subject, background }

class DepthCanvasPreview extends StatefulWidget {
  final DepthWallpaperConfig config;
  final CanvasDragTarget dragTarget;
  final ValueChanged<Offset> onDragDelta;
  final ValueChanged<double>? onPinchScale;
  final bool fullScreenClean;

  const DepthCanvasPreview({
    super.key,
    required this.config,
    required this.dragTarget,
    required this.onDragDelta,
    this.onPinchScale,
    this.fullScreenClean = false,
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
  double _lastScale = 1.0;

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
      _tiltX = (_tiltX * 0.88 + event.y * 0.14).clamp(-1.0, 1.0);
      _tiltY = (_tiltY * 0.88 + event.x * 0.14).clamp(-1.0, 1.0);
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
    } catch (_) {}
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

  FontWeight _weightFromInt(int w) {
    if (w <= 150) return FontWeight.w100;
    if (w <= 250) return FontWeight.w200;
    if (w <= 350) return FontWeight.w300;
    if (w <= 450) return FontWeight.w400;
    if (w <= 550) return FontWeight.w500;
    if (w <= 650) return FontWeight.w600;
    if (w <= 750) return FontWeight.w700;
    if (w <= 850) return FontWeight.w800;
    return FontWeight.w900;
  }

  TextStyle _resolveFont(double size, Color color,
      {FontWeight? overrideWeight}) {
    final cfg = widget.config;
    final fw = overrideWeight ?? _weightFromInt(cfg.clockWeight);
    final ls = cfg.clockScript == ClockScriptMode.gujarati
        ? 0.0
        : cfg.clockLetterSpacing;

    if (cfg.customFontPath != null && cfg.fontFamily == 'CustomUserFont') {
      return TextStyle(
        fontFamily: 'CustomUserFont',
        fontSize: size,
        fontWeight: fw,
        color: color,
        letterSpacing: ls,
        height: 0.90,
      );
    }

    try {
      return GoogleFonts.getFont(
        cfg.fontFamily,
        fontSize: size,
        fontWeight: fw,
        color: color,
        letterSpacing: ls,
        height: cfg.clockScript == ClockScriptMode.gujarati ? 1.04 : 0.88,
      );
    } catch (_) {
      return GoogleFonts.fredoka(
        fontSize: size,
        fontWeight: fw,
        color: color,
        letterSpacing: ls,
        height: 0.88,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config;
    final parallaxPx = 18.0 * cfg.parallaxStrength;
    final fgShift =
        Offset(_tiltX * parallaxPx * 1.30, _tiltY * parallaxPx * 1.30);

    var hourStr = cfg.is24HourFormat
        ? DateFormat('HH').format(_now)
        : DateFormat('hh').format(_now);
    var minStr = DateFormat('mm').format(_now);
    var dateStr = DateFormat(cfg.dateFormat).format(_now).toUpperCase();
    var dayOnlyStr = DateFormat('EEEE').format(_now).toUpperCase();
    var shortDateStr = DateFormat('d MMM yyyy').format(_now).toUpperCase();

    if (cfg.clockScript == ClockScriptMode.gujarati) {
      hourStr = GujaratiLocaleHelper.toGujaratiDigits(hourStr);
      minStr = GujaratiLocaleHelper.toGujaratiDigits(minStr);
      dateStr = GujaratiLocaleHelper.formatGujaratiDate(_now, cfg.dateFormat);
      dayOnlyStr = GujaratiLocaleHelper.formatGujaratiDate(_now, 'EEEE');
      shortDateStr = GujaratiLocaleHelper.formatGujaratiDate(_now, 'MMMM d');
    }
    final timeStr = '$hourStr:$minStr';

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final baseFontSize = (w * 0.245) * cfg.clockScale;

        final useGpuShader =
            _program != null && _colorImage != null && _depthImage != null;

        final clockLayer = _buildClockAndDateLayer(
          w: w,
          h: h,
          baseFontSize: baseFontSize,
          hourStr: hourStr,
          minStr: minStr,
          timeStr: timeStr,
          dateStr: dateStr,
          dayOnlyStr: dayOnlyStr,
          shortDateStr: shortDateStr,
        );

        final subjectLayer = _buildSubjectCutoutLayer(
          w: w,
          h: h,
          fgShift: fgShift,
        );

        return ClipRRect(
          borderRadius:
              BorderRadius.circular(widget.fullScreenClean ? 0 : 28),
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
            onScaleStart: (_) => _lastScale = 1.0,
            onScaleUpdate: (details) {
              if (details.pointerCount >= 2 && widget.onPinchScale != null) {
                final scaleDelta = details.scale / _lastScale;
                _lastScale = details.scale;
                widget.onPinchScale!(scaleDelta);
              } else {
                widget.onDragDelta(Offset(
                  details.focalPointDelta.dx / w,
                  details.focalPointDelta.dy / h,
                ));
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // LAYER 1: 2.5D GPU Shader Background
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
                              bgZoom: cfg.bgZoom,
                              bgPan: Offset(cfg.bgOffsetX, cfg.bgOffsetY),
                            ),
                          )
                        : Transform.translate(
                            offset: Offset(w * cfg.bgOffsetX, h * cfg.bgOffsetY),
                            child: Transform.scale(
                              scale: cfg.bgZoom,
                              child: Image.file(
                                File(cfg.originalImagePath),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                  ),
                ),

                if (cfg.backgroundDimming > 0)
                  Container(
                    color: Colors.black.withValues(alpha: cfg.backgroundDimming),
                  ),

                // OPTIONAL LAYER 1.5: DepthPix Vertical Backdrop Strip behind clock!
                if (cfg.clockRibbonEnabled)
                  Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      width: w * cfg.clockRibbonWidth,
                      height: h * 0.62,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(cfg.clockRibbonColor)
                                .withValues(alpha: cfg.clockRibbonOpacity),
                            Color(cfg.clockRibbonColor).withValues(
                                alpha: cfg.clockRibbonOpacity * 0.72),
                            Color(cfg.clockRibbonColor).withValues(alpha: 0.0),
                          ],
                          stops: const [0.0, 0.75, 1.0],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                  ),

                // LAYER 2 & 3: Z-Order (Clock Front vs 3D Depth)
                if (cfg.clockInFront) ...[
                  if (subjectLayer != null) subjectLayer,
                  clockLayer,
                ] else ...[
                  clockLayer,
                  if (subjectLayer != null) subjectLayer,
                ],

                // LAYER 4: Optional Frame Overlay
                if (cfg.frameStyle != FrameStylePreset.none)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _FrameOverlayPainter(
                        style: cfg.frameStyle,
                        color: Color(cfg.frameColor),
                        thickness: cfg.frameThickness,
                      ),
                    ),
                  ),

                if (!widget.fullScreenClean)
                  Positioned(
                    top: 10,
                    left: 14,
                    right: 14,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Icon(Icons.lock_outline,
                            size: 13, color: Colors.white70),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            cfg.clockInFront
                                ? 'Clock: FRONT • Drag ${_dragLabel()}'
                                : '3D Depth • Drag ${_dragLabel()}',
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: Colors.white70,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(Icons.battery_5_bar,
                            size: 15, color: Colors.white70),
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

  String _dragLabel() {
    switch (widget.dragTarget) {
      case CanvasDragTarget.clock:
        return 'Clock';
      case CanvasDragTarget.subject:
        return 'Subject';
      case CanvasDragTarget.background:
        return 'Photo';
    }
  }

  Widget? _buildSubjectCutoutLayer({
    required double w,
    required double h,
    required Offset fgShift,
  }) {
    final cfg = widget.config;
    if (!cfg.enableDepthOcclusion || cfg.foregroundCutoutPath.isEmpty) {
      return null;
    }

    final totalScale = cfg.bgZoom * cfg.subjectScale;
    final totalOffset = Offset(
      w * (cfg.bgOffsetX + cfg.subjectOffsetX) + fgShift.dx,
      h * (cfg.bgOffsetY + cfg.subjectOffsetY) + fgShift.dy,
    );

    return IgnorePointer(
      child: Transform.translate(
        offset: totalOffset,
        child: Transform.scale(
          scale: totalScale,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cfg.subjectRimGlowIntensity > 0.02)
                ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: 11 * cfg.subjectRimGlowIntensity,
                    sigmaY: 11 * cfg.subjectRimGlowIntensity,
                  ),
                  child: ColorFiltered(
                    colorFilter: ColorFilter.mode(
                      Color(cfg.subjectRimGlowColor).withValues(
                        alpha: 0.45 * cfg.subjectRimGlowIntensity,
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
                  _subjectColorMatrix(cfg.subjectVibrance, cfg.subjectExposure),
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
    );
  }

  Widget _buildClockAndDateLayer({
    required double w,
    required double h,
    required double baseFontSize,
    required String hourStr,
    required String minStr,
    required String timeStr,
    required String dateStr,
    required String dayOnlyStr,
    required String shortDateStr,
  }) {
    final cfg = widget.config;
    final dateWidget = cfg.dateStyle == DateStylePreset.hidden
        ? const SizedBox.shrink()
        : _buildStyledDate(w, dateStr, dayOnlyStr, shortDateStr);

    final effectiveStretch =
        cfg.clockLayout == ClockLayoutStyle.iphoneLongStretch
            ? cfg.clockStretchY.clamp(1.25, 2.40)
            : cfg.clockStretchY;

    final clockWidget = Transform(
      alignment: Alignment.topCenter,
      transform: Matrix4.diagonal3Values(1.0, effectiveStretch, 1.0),
      child: _buildStyledClock(w, baseFontSize, hourStr, minStr, timeStr),
    );

    return Stack(
      children: [
        if (cfg.datePosition == DatePosition.topHeader &&
            cfg.dateStyle != DateStylePreset.hidden)
          Positioned(
            top: h * 0.068,
            left: 16,
            right: 16,
            child: Center(child: dateWidget),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: h * cfg.clockOffsetY,
          child: Transform.translate(
            offset: Offset(w * cfg.clockOffsetX, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cfg.datePosition == DatePosition.aboveClock) ...[
                  dateWidget,
                  const SizedBox(height: 2),
                ],
                clockWidget,
                if (cfg.datePosition == DatePosition.belowClock) ...[
                  SizedBox(height: 8 * effectiveStretch),
                  dateWidget,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStyledDate(
      double w, String dateStr, String dayOnlyStr, String shortDateStr) {
    final cfg = widget.config;
    final size = (w * 0.042 * cfg.dateScale).clamp(10.0, 28.0);
    final dColor = Color(cfg.dateColor).withValues(alpha: 0.96);

    final dateFont = cfg.clockScript == ClockScriptMode.gujarati
        ? GoogleFonts.notoSansGujarati(
            fontSize: size * 1.05,
            fontWeight: FontWeight.w800,
            color: dColor,
          )
        : (cfg.dateStyle == DateStylePreset.comicItalic
            ? GoogleFonts.permanentMarker(
                fontSize: size * 1.08,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: dColor,
              )
            : GoogleFonts.inter(
                fontSize: size * 0.90,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
                color: dColor,
                shadows: [
                  Shadow(
                      blurRadius: 8,
                      color: Colors.black.withValues(alpha: 0.45)),
                ],
              ));

    switch (cfg.dateStyle) {
      case DateStylePreset.comicItalic:
        return Text(dateStr, style: dateFont);
      case DateStylePreset.frostedPill:
        return ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: dColor.withValues(alpha: 0.45), width: 1.0),
              ),
              child: Text(dateStr, style: dateFont),
            ),
          ),
        );
      case DateStylePreset.accentDivider:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 18, height: 1.5, color: dColor.withValues(alpha: 0.7)),
            const SizedBox(width: 8),
            Text(dateStr, style: dateFont),
            const SizedBox(width: 8),
            Container(
                width: 18, height: 1.5, color: dColor.withValues(alpha: 0.7)),
          ],
        );
      case DateStylePreset.editorialPair:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(dayOnlyStr, style: dateFont.copyWith(fontSize: size * 1.24)),
            Text(shortDateStr,
                style: dateFont.copyWith(
                    fontSize: size * 0.82,
                    color: dColor.withValues(alpha: 0.78))),
          ],
        );
      case DateStylePreset.outlinedTag:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            border: Border.all(color: dColor, width: 1.2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(dateStr, style: dateFont),
        );
      case DateStylePreset.hidden:
        return const SizedBox.shrink();
      case DateStylePreset.minimalCaps:
        return Text(dateStr, style: dateFont);
    }
  }

  Widget _buildStyledClock(double w, double fontSize, String hourStr,
      String minStr, String timeStr) {
    final cfg = widget.config;
    final pColor =
        Color(cfg.clockPrimaryColor).withValues(alpha: cfg.clockOpacity);
    final aColor =
        Color(cfg.clockAccentColor).withValues(alpha: cfg.clockOpacity);
    final oColor = Color(cfg.clockOutlineColor);

    Widget renderDigits(String text, double sz,
        {Color? overrideColor, FontWeight? forceWeight, double? forceStroke}) {
      final col = overrideColor ?? pColor;
      final isLiquidGlass =
          cfg.clockLayout == ClockLayoutStyle.iphoneLiquidGlass;
      final isHollow = cfg.clockLayout == ClockLayoutStyle.hollowOutline;
      final strokeW = forceStroke ??
          (cfg.clockLayout == ClockLayoutStyle.neonGlow
              ? 2.4
              : (isHollow
                  ? 2.6
                  : (isLiquidGlass ? 1.5 : cfg.clockOutlineWidth)));

      final shadows = cfg.clockLayout == ClockLayoutStyle.neonGlow
          ? [
              Shadow(blurRadius: 18, color: aColor.withValues(alpha: 0.95)),
              Shadow(blurRadius: 34, color: col.withValues(alpha: 0.75)),
            ]
          : isLiquidGlass
              ? [
                  Shadow(
                      blurRadius: 20,
                      color: Colors.white.withValues(alpha: 0.35)),
                  Shadow(
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                      color: Colors.black.withValues(alpha: 0.32)),
                ]
              : (cfg.clockShadowStrength > 0
                  ? [
                      Shadow(
                        blurRadius: 16 * cfg.clockShadowStrength,
                        offset: const Offset(0, 4),
                        color: Colors.black
                            .withValues(alpha: 0.45 * cfg.clockShadowStrength),
                      )
                    ]
                  : null);

      Widget fillText = Text(
        text,
        style: _resolveFont(
          sz,
          isHollow
              ? Colors.transparent
              : (isLiquidGlass ? col.withValues(alpha: 0.42) : col),
          overrideWeight: forceWeight,
        ).copyWith(shadows: shadows),
      );

      if (cfg.clockLayout == ClockLayoutStyle.gradientLuxury || isLiquidGlass) {
        fillText = ShaderMask(
          shaderCallback: (bounds) => LinearGradient(
            colors: isLiquidGlass
                ? [
                    Colors.white.withValues(alpha: 0.85),
                    col.withValues(alpha: 0.35),
                    aColor.withValues(alpha: 0.60),
                  ]
                : [col, aColor],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ).createShader(bounds),
          child: Text(text,
              style: _resolveFont(sz, Colors.white, overrideWeight: forceWeight)
                  .copyWith(shadows: shadows)),
        );
      }

      return Stack(
        alignment: Alignment.center,
        children: [
          if (strokeW > 0.1)
            Text(
              text,
              style: _resolveFont(sz, col, overrideWeight: forceWeight)
                  .copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeJoin = StrokeJoin.round
                  ..strokeCap = StrokeCap.round
                  ..strokeWidth = strokeW * 2.4
                  ..color = isLiquidGlass
                      ? Colors.white.withValues(alpha: 0.72)
                      : (isHollow ? col : oColor),
              ),
            ),
          if (!isHollow) fillText,
        ],
      );
    }

    switch (cfg.clockLayout) {
      case ClockLayoutStyle.depthpixBubbleStacked:
        final sw = cfg.clockOutlineWidth > 0 ? cfg.clockOutlineWidth : 4.2;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            renderDigits(hourStr, fontSize * 1.18,
                overrideColor: pColor, forceStroke: sw),
            Transform.translate(
              offset: Offset(0, -fontSize * 0.14),
              child: renderDigits(minStr, fontSize * 1.18,
                  overrideColor: aColor, forceStroke: sw),
            ),
          ],
        );

      case ClockLayoutStyle.iphoneLongStretch:
        return renderDigits(timeStr, fontSize * 1.06);

      case ClockLayoutStyle.iphoneBigBold:
        return renderDigits(timeStr, fontSize * 1.22,
            forceWeight: FontWeight.w800);

      case ClockLayoutStyle.iphoneSmallCompact:
        return renderDigits(timeStr, fontSize * 0.70);

      case ClockLayoutStyle.iphoneLiquidGlass:
        return renderDigits(timeStr, fontSize * 1.10);

      case ClockLayoutStyle.stackedGiant:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            renderDigits(hourStr, fontSize * 1.12),
            Transform.translate(
              offset: Offset(0, -fontSize * 0.12),
              child: renderDigits(minStr, fontSize * 1.12,
                  overrideColor: aColor),
            ),
          ],
        );

      case ClockLayoutStyle.magazineOffset:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.translate(
              offset: Offset(-w * 0.12, 0),
              child: renderDigits(hourStr, fontSize * 1.05),
            ),
            Transform.translate(
              offset: Offset(w * 0.12, -fontSize * 0.18),
              child: renderDigits(minStr, fontSize * 1.05,
                  overrideColor: aColor),
            ),
          ],
        );

      case ClockLayoutStyle.splitFrame:
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: w * 0.05),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              renderDigits(hourStr, fontSize * 0.92),
              renderDigits(minStr, fontSize * 0.92, overrideColor: aColor),
            ],
          ),
        );

      case ClockLayoutStyle.verticalSide:
        return Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.only(right: w * 0.08),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...hourStr.split('').map((c) => renderDigits(c, fontSize * 0.72)),
                Container(
                    width: 18,
                    height: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: aColor),
                ...minStr.split('').map((c) => renderDigits(c, fontSize * 0.72,
                    overrideColor: aColor)),
              ],
            ),
          ),
        );

      case ClockLayoutStyle.glassCard:
        final blur = cfg.clockGlassBlur > 0 ? cfg.clockGlassBlur : 14.0;
        return ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28), width: 1.2),
              ),
              child: renderDigits(timeStr, fontSize * 0.92),
            ),
          ),
        );

      case ClockLayoutStyle.swissMinimal:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            renderDigits(timeStr, fontSize * 0.92, forceWeight: FontWeight.w300),
            Container(
              width: w * 0.28,
              height: 2.0,
              margin: const EdgeInsets.only(top: 6),
              color: aColor,
            ),
          ],
        );

      case ClockLayoutStyle.neonGlow:
      case ClockLayoutStyle.hollowOutline:
      case ClockLayoutStyle.gradientLuxury:
      case ClockLayoutStyle.classicWide:
        return renderDigits(timeStr, fontSize);
    }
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

class _FrameOverlayPainter extends CustomPainter {
  final FrameStylePreset style;
  final Color color;
  final double thickness;

  _FrameOverlayPainter({
    required this.style,
    required this.color,
    required this.thickness,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final sw = (1.6 * thickness).clamp(0.8, 6.0);

    switch (style) {
      case FrameStylePreset.none:
        return;
      case FrameStylePreset.hairlineMuseum:
        final p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw
          ..color = color.withValues(alpha: 0.78);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(14, 14, w - 28, h - 28),
            const Radius.circular(20),
          ),
          p,
        );
        break;
      case FrameStylePreset.doubleGallery:
        final p1 = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw
          ..color = color.withValues(alpha: 0.82);
        final p2 = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw * 0.6
          ..color = color.withValues(alpha: 0.45);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(12, 12, w - 24, h - 24), const Radius.circular(22)),
          p1,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(20, 20, w - 40, h - 40), const Radius.circular(16)),
          p2,
        );
        break;
      case FrameStylePreset.frostedBezel:
        final p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10 * thickness
          ..color = color.withValues(alpha: 0.22);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(6, 6, w - 12, h - 12), const Radius.circular(26)),
          p,
        );
        break;
      case FrameStylePreset.neonOledEdge:
        final glow = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw * 3.5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
          ..color = color.withValues(alpha: 0.85);
        final core = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw
          ..color = Colors.white.withValues(alpha: 0.92);
        final rrect = RRect.fromRectAndRadius(
            Rect.fromLTWH(8, 8, w - 16, h - 16), const Radius.circular(24));
        canvas.drawRRect(rrect, glow);
        canvas.drawRRect(rrect, core);
        break;
      case FrameStylePreset.cornerViewfinder:
        final p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw * 1.4
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.85);
        const pad = 18.0;
        const len = 24.0;
        canvas.drawLine(const Offset(pad, pad), const Offset(pad + len, pad), p);
        canvas.drawLine(const Offset(pad, pad), const Offset(pad, pad + len), p);
        canvas.drawLine(Offset(w - pad, pad), Offset(w - pad - len, pad), p);
        canvas.drawLine(Offset(w - pad, pad), Offset(w - pad, pad + len), p);
        canvas.drawLine(Offset(pad, h - pad), Offset(pad + len, h - pad), p);
        canvas.drawLine(Offset(pad, h - pad), Offset(pad, h - pad - len), p);
        canvas.drawLine(
            Offset(w - pad, h - pad), Offset(w - pad - len, h - pad), p);
        canvas.drawLine(
            Offset(w - pad, h - pad), Offset(w - pad, h - pad - len), p);
        break;
      case FrameStylePreset.polaroidCard:
        final p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14 * thickness
          ..color = color.withValues(alpha: 0.90);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        final bottomBar = Paint()..color = color.withValues(alpha: 0.90);
        canvas.drawRect(Rect.fromLTWH(0, h - 36, w, 36), bottomBar);
        break;
      case FrameStylePreset.cinemaVignette:
        final p = Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.55),
            ],
            stops: const [0.55, 1.0],
          ).createShader(Rect.fromLTWH(0, 0, w, h));
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _FrameOverlayPainter oldDelegate) => true;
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
  final double bgZoom;
  final Offset bgPan;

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
    required this.bgZoom,
    required this.bgPan,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, colorImage.width.toDouble());
    shader.setFloat(3, colorImage.height.toDouble());
    shader.setFloat(4, tilt.dx);
    shader.setFloat(5, tilt.dy);
    shader.setFloat(6, time);
    shader.setFloat(7, ambientLux);
    shader.setFloat(8, parallaxAmt);
    shader.setFloat(9, relightAmt);
    shader.setFloat(10, fogAmt);
    shader.setFloat(11, touchNorm.dx);
    shader.setFloat(12, touchNorm.dy);
    shader.setFloat(13, touchRipple);
    shader.setFloat(14, accentColor.r);
    shader.setFloat(15, accentColor.g);
    shader.setFloat(16, accentColor.b);
    shader.setFloat(17, bgZoom);
    shader.setFloat(18, bgPan.dx);
    shader.setFloat(19, bgPan.dy);

    shader.setImageSampler(0, colorImage);
    shader.setImageSampler(1, depthImage);

    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _ImpellerDepth25DPainter oldDelegate) => true;
}
