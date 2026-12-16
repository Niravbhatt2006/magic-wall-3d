import 'dart:convert';

enum ClockLayoutStyle {
  depthpixBubbleStacked, // Signature DepthPix: White Hours + Yellow Minutes + Thick Black Outline!
  iphoneLongStretch,     // iOS 26 tall stretched clock behind subject
  iphoneBigBold,         // iPhone Big heavy display numerals
  iphoneSmallCompact,    // iPhone Compact clean top clock
  iphoneLiquidGlass,     // iOS 26 translucent Liquid Glass glowing numerals
  classicWide,           // Standard clean horizontal 06:21
  stackedGiant,          // Giant 2-line 06 over 21
  magazineOffset,        // Staggered editorial 06 / 21
  splitFrame,            // 06 left, 21 right framing subject
  glassCard,             // Frosted glass pill card
  neonGlow,              // OLED neon tube glow
  hollowOutline,         // Transparent fill + crisp outline
  gradientLuxury,        // 2-tone gradient numerals
  verticalSide,          // Side column editorial
  swissMinimal,          // Minimal with hairline bar
}

enum ClockScriptMode {
  english,
  gujarati,
}

enum DateStylePreset {
  comicItalic,   // Signature DepthPix bold italic/brush date (13 DEC 2026)
  minimalCaps,
  frostedPill,
  accentDivider,
  editorialPair,
  outlinedTag,
  hidden,
}

enum DatePosition {
  aboveClock,
  belowClock,
  topHeader,
}

enum FrameStylePreset {
  none,
  hairlineMuseum,
  doubleGallery,
  frostedBezel,
  neonOledEdge,
  cornerViewfinder,
  polaroidCard,
  cinemaVignette,
}

enum BackgroundLutPreset {
  none,
  cinematicTealOrange,
  moodyMatte,
  goldenHour,
  cyberNeon,
  noirHighContrast,
  vividPop,
}

class SubjectBounds {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const SubjectBounds({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  double get width => (right - left).clamp(0.05, 1.0);
  double get height => (bottom - top).clamp(0.05, 1.0);
  double get centerX => (left + right) / 2.0;

  Map<String, dynamic> toJson() => {
        'left': left,
        'top': top,
        'right': right,
        'bottom': bottom,
      };

  factory SubjectBounds.fromJson(Map<String, dynamic> json) => SubjectBounds(
        left: (json['left'] as num?)?.toDouble() ?? 0.2,
        top: (json['top'] as num?)?.toDouble() ?? 0.25,
        right: (json['right'] as num?)?.toDouble() ?? 0.8,
        bottom: (json['bottom'] as num?)?.toDouble() ?? 1.0,
      );
}

class DepthWallpaperConfig {
  final String originalImagePath;
  final String foregroundCutoutPath;
  final String depthMapPath;
  final String depthEngineUsed;
  final int imageWidth;
  final int imageHeight;
  final SubjectBounds subjectBounds;
  final List<String> detectedLabels;
  final String detectedArchetype;

  // Z-Order
  final bool clockInFront;
  final bool enableDepthOcclusion;

  // Clock Layout, Colors, Outline & Optional Vertical DepthPix Ribbon
  final ClockLayoutStyle clockLayout;
  final ClockScriptMode clockScript;
  final String fontFamily;
  final String? customFontPath;
  final int clockWeight;
  final double clockScale;
  final double clockOffsetX;
  final double clockOffsetY;
  final double clockStretchY;
  final double clockLetterSpacing;
  final bool is24HourFormat;
  final int clockPrimaryColor;   // Hours color (e.g., White)
  final int clockAccentColor;    // Minutes color (e.g., Yellow)
  final int clockOutlineColor;   // Stroke color (e.g., Black #111111)
  final double clockOpacity;
  final double clockGlassBlur;
  final double clockOutlineWidth; // 0.0 .. 8.0
  final double clockShadowStrength;

  // DepthPix Vertical Backdrop Strip behind clock
  final bool clockRibbonEnabled;
  final int clockRibbonColor;
  final double clockRibbonOpacity; // 0.0 .. 0.65
  final double clockRibbonWidth;   // 0.30 .. 0.78 fraction of screen width

  // Date Styles & Controls
  final DateStylePreset dateStyle;
  final DatePosition datePosition;
  final String dateFormat;
  final double dateScale;
  final int dateColor;

  // Independent Background & Subject Zoom / Resize / Pan
  final double bgZoom;
  final double bgOffsetX;
  final double bgOffsetY;
  final double subjectScale;
  final double subjectOffsetX;
  final double subjectOffsetY;

  // Optional Frame
  final FrameStylePreset frameStyle;
  final int frameColor;
  final double frameThickness;

  // Split Grading & Blur
  final BackgroundLutPreset backgroundLut;
  final double backgroundBlurSigma;
  final double backgroundDimming;
  final double subjectVibrance;
  final double subjectExposure;
  final int subjectRimGlowColor;
  final double subjectRimGlowIntensity;

  // 2.5D Motion & Hardware Effects
  final double parallaxStrength;
  final double relightingIntensity;
  final double atmosphericFogIntensity;
  final bool enableUltraHdrGainMap;
  final bool enableTouchRipple;
  final bool enableAmbientLuxSync;

  const DepthWallpaperConfig({
    required this.originalImagePath,
    required this.foregroundCutoutPath,
    required this.depthMapPath,
    this.depthEngineUsed = 'MLKit-ContinuousDepth',
    this.imageWidth = 1080,
    this.imageHeight = 2222,
    required this.subjectBounds,
    this.detectedLabels = const [],
    this.detectedArchetype = 'DepthPix Studio',
    this.clockInFront = false,
    this.enableDepthOcclusion = true,
    this.clockLayout = ClockLayoutStyle.depthpixBubbleStacked,
    this.clockScript = ClockScriptMode.english,
    this.fontFamily = 'Fredoka',
    this.customFontPath,
    this.clockWeight = 800,
    this.clockScale = 1.25,
    this.clockOffsetX = 0.0,
    this.clockOffsetY = 0.08,
    this.clockStretchY = 1.05,
    this.clockLetterSpacing = 2.0,
    this.is24HourFormat = false,
    this.clockPrimaryColor = 0xFFFFFFFF,
    this.clockAccentColor = 0xFFFFEA00,
    this.clockOutlineColor = 0xFF111111,
    this.clockOpacity = 1.0,
    this.clockGlassBlur = 0.0,
    this.clockOutlineWidth = 4.2,
    this.clockShadowStrength = 0.25,
    this.clockRibbonEnabled = true,
    this.clockRibbonColor = 0xFF8C7A2B,
    this.clockRibbonOpacity = 0.28,
    this.clockRibbonWidth = 0.56,
    this.dateStyle = DateStylePreset.comicItalic,
    this.datePosition = DatePosition.aboveClock,
    this.dateFormat = 'dd MMM yyyy',
    this.dateScale = 1.15,
    this.dateColor = 0xFF111111,
    this.bgZoom = 1.0,
    this.bgOffsetX = 0.0,
    this.bgOffsetY = 0.0,
    this.subjectScale = 1.0,
    this.subjectOffsetX = 0.0,
    this.subjectOffsetY = 0.0,
    this.frameStyle = FrameStylePreset.none,
    this.frameColor = 0xFFFFFFFF,
    this.frameThickness = 1.2,
    this.backgroundLut = BackgroundLutPreset.none,
    this.backgroundBlurSigma = 0.0,
    this.backgroundDimming = 0.0,
    this.subjectVibrance = 1.06,
    this.subjectExposure = 0.0,
    this.subjectRimGlowColor = 0xFFFFFFFF,
    this.subjectRimGlowIntensity = 0.0,
    this.parallaxStrength = 0.72,
    this.relightingIntensity = 0.35,
    this.atmosphericFogIntensity = 0.0,
    this.enableUltraHdrGainMap = true,
    this.enableTouchRipple = true,
    this.enableAmbientLuxSync = true,
  });

  DepthWallpaperConfig copyWith({
    String? originalImagePath,
    String? foregroundCutoutPath,
    String? depthMapPath,
    String? depthEngineUsed,
    int? imageWidth,
    int? imageHeight,
    SubjectBounds? subjectBounds,
    List<String>? detectedLabels,
    String? detectedArchetype,
    bool? clockInFront,
    bool? enableDepthOcclusion,
    ClockLayoutStyle? clockLayout,
    ClockScriptMode? clockScript,
    String? fontFamily,
    String? customFontPath,
    bool clearCustomFont = false,
    int? clockWeight,
    double? clockScale,
    double? clockOffsetX,
    double? clockOffsetY,
    double? clockStretchY,
    double? clockLetterSpacing,
    bool? is24HourFormat,
    int? clockPrimaryColor,
    int? clockAccentColor,
    int? clockOutlineColor,
    double? clockOpacity,
    double? clockGlassBlur,
    double? clockOutlineWidth,
    double? clockShadowStrength,
    bool? clockRibbonEnabled,
    int? clockRibbonColor,
    double? clockRibbonOpacity,
    double? clockRibbonWidth,
    DateStylePreset? dateStyle,
    DatePosition? datePosition,
    String? dateFormat,
    double? dateScale,
    int? dateColor,
    double? bgZoom,
    double? bgOffsetX,
    double? bgOffsetY,
    double? subjectScale,
    double? subjectOffsetX,
    double? subjectOffsetY,
    FrameStylePreset? frameStyle,
    int? frameColor,
    double? frameThickness,
    BackgroundLutPreset? backgroundLut,
    double? backgroundBlurSigma,
    double? backgroundDimming,
    double? subjectVibrance,
    double? subjectExposure,
    int? subjectRimGlowColor,
    double? subjectRimGlowIntensity,
    double? parallaxStrength,
    double? relightingIntensity,
    double? atmosphericFogIntensity,
    bool? enableUltraHdrGainMap,
    bool? enableTouchRipple,
    bool? enableAmbientLuxSync,
  }) {
    return DepthWallpaperConfig(
      originalImagePath: originalImagePath ?? this.originalImagePath,
      foregroundCutoutPath: foregroundCutoutPath ?? this.foregroundCutoutPath,
      depthMapPath: depthMapPath ?? this.depthMapPath,
      depthEngineUsed: depthEngineUsed ?? this.depthEngineUsed,
      imageWidth: imageWidth ?? this.imageWidth,
      imageHeight: imageHeight ?? this.imageHeight,
      subjectBounds: subjectBounds ?? this.subjectBounds,
      detectedLabels: detectedLabels ?? this.detectedLabels,
      detectedArchetype: detectedArchetype ?? this.detectedArchetype,
      clockInFront: clockInFront ?? this.clockInFront,
      enableDepthOcclusion: enableDepthOcclusion ?? this.enableDepthOcclusion,
      clockLayout: clockLayout ?? this.clockLayout,
      clockScript: clockScript ?? this.clockScript,
      fontFamily: fontFamily ?? this.fontFamily,
      customFontPath:
          clearCustomFont ? null : (customFontPath ?? this.customFontPath),
      clockWeight: clockWeight ?? this.clockWeight,
      clockScale: clockScale ?? this.clockScale,
      clockOffsetX: clockOffsetX ?? this.clockOffsetX,
      clockOffsetY: clockOffsetY ?? this.clockOffsetY,
      clockStretchY: clockStretchY ?? this.clockStretchY,
      clockLetterSpacing: clockLetterSpacing ?? this.clockLetterSpacing,
      is24HourFormat: is24HourFormat ?? this.is24HourFormat,
      clockPrimaryColor: clockPrimaryColor ?? this.clockPrimaryColor,
      clockAccentColor: clockAccentColor ?? this.clockAccentColor,
      clockOutlineColor: clockOutlineColor ?? this.clockOutlineColor,
      clockOpacity: clockOpacity ?? this.clockOpacity,
      clockGlassBlur: clockGlassBlur ?? this.clockGlassBlur,
      clockOutlineWidth: clockOutlineWidth ?? this.clockOutlineWidth,
      clockShadowStrength: clockShadowStrength ?? this.clockShadowStrength,
      clockRibbonEnabled: clockRibbonEnabled ?? this.clockRibbonEnabled,
      clockRibbonColor: clockRibbonColor ?? this.clockRibbonColor,
      clockRibbonOpacity: clockRibbonOpacity ?? this.clockRibbonOpacity,
      clockRibbonWidth: clockRibbonWidth ?? this.clockRibbonWidth,
      dateStyle: dateStyle ?? this.dateStyle,
      datePosition: datePosition ?? this.datePosition,
      dateFormat: dateFormat ?? this.dateFormat,
      dateScale: dateScale ?? this.dateScale,
      dateColor: dateColor ?? this.dateColor,
      bgZoom: bgZoom ?? this.bgZoom,
      bgOffsetX: bgOffsetX ?? this.bgOffsetX,
      bgOffsetY: bgOffsetY ?? this.bgOffsetY,
      subjectScale: subjectScale ?? this.subjectScale,
      subjectOffsetX: subjectOffsetX ?? this.subjectOffsetX,
      subjectOffsetY: subjectOffsetY ?? this.subjectOffsetY,
      frameStyle: frameStyle ?? this.frameStyle,
      frameColor: frameColor ?? this.frameColor,
      frameThickness: frameThickness ?? this.frameThickness,
      backgroundLut: backgroundLut ?? this.backgroundLut,
      backgroundBlurSigma: backgroundBlurSigma ?? this.backgroundBlurSigma,
      backgroundDimming: backgroundDimming ?? this.backgroundDimming,
      subjectVibrance: subjectVibrance ?? this.subjectVibrance,
      subjectExposure: subjectExposure ?? this.subjectExposure,
      subjectRimGlowColor: subjectRimGlowColor ?? this.subjectRimGlowColor,
      subjectRimGlowIntensity:
          subjectRimGlowIntensity ?? this.subjectRimGlowIntensity,
      parallaxStrength: parallaxStrength ?? this.parallaxStrength,
      relightingIntensity: relightingIntensity ?? this.relightingIntensity,
      atmosphericFogIntensity:
          atmosphericFogIntensity ?? this.atmosphericFogIntensity,
      enableUltraHdrGainMap:
          enableUltraHdrGainMap ?? this.enableUltraHdrGainMap,
      enableTouchRipple: enableTouchRipple ?? this.enableTouchRipple,
      enableAmbientLuxSync: enableAmbientLuxSync ?? this.enableAmbientLuxSync,
    );
  }

  Map<String, dynamic> toJson() => {
        'originalImagePath': originalImagePath,
        'foregroundCutoutPath': foregroundCutoutPath,
        'depthMapPath': depthMapPath,
        'depthEngineUsed': depthEngineUsed,
        'imageWidth': imageWidth,
        'imageHeight': imageHeight,
        'subjectBounds': subjectBounds.toJson(),
        'detectedLabels': detectedLabels,
        'detectedArchetype': detectedArchetype,
        'clockInFront': clockInFront,
        'enableDepthOcclusion': enableDepthOcclusion,
        'clockLayout': clockLayout.name,
        'clockScript': clockScript.name,
        'fontFamily': fontFamily,
        'customFontPath': customFontPath,
        'clockWeight': clockWeight,
        'clockScale': clockScale,
        'clockOffsetX': clockOffsetX,
        'clockOffsetY': clockOffsetY,
        'clockStretchY': clockStretchY,
        'clockLetterSpacing': clockLetterSpacing,
        'is24HourFormat': is24HourFormat,
        'clockPrimaryColor': clockPrimaryColor,
        'clockAccentColor': clockAccentColor,
        'clockOutlineColor': clockOutlineColor,
        'clockOpacity': clockOpacity,
        'clockGlassBlur': clockGlassBlur,
        'clockOutlineWidth': clockOutlineWidth,
        'clockShadowStrength': clockShadowStrength,
        'clockRibbonEnabled': clockRibbonEnabled,
        'clockRibbonColor': clockRibbonColor,
        'clockRibbonOpacity': clockRibbonOpacity,
        'clockRibbonWidth': clockRibbonWidth,
        'dateStyle': dateStyle.name,
        'datePosition': datePosition.name,
        'dateFormat': dateFormat,
        'dateScale': dateScale,
        'dateColor': dateColor,
        'bgZoom': bgZoom,
        'bgOffsetX': bgOffsetX,
        'bgOffsetY': bgOffsetY,
        'subjectScale': subjectScale,
        'subjectOffsetX': subjectOffsetX,
        'subjectOffsetY': subjectOffsetY,
        'frameStyle': frameStyle.name,
        'frameColor': frameColor,
        'frameThickness': frameThickness,
        'backgroundLut': backgroundLut.name,
        'backgroundBlurSigma': backgroundBlurSigma,
        'backgroundDimming': backgroundDimming,
        'subjectVibrance': subjectVibrance,
        'subjectExposure': subjectExposure,
        'subjectRimGlowColor': subjectRimGlowColor,
        'subjectRimGlowIntensity': subjectRimGlowIntensity,
        'parallaxStrength': parallaxStrength,
        'relightingIntensity': relightingIntensity,
        'atmosphericFogIntensity': atmosphericFogIntensity,
        'enableUltraHdrGainMap': enableUltraHdrGainMap,
        'enableTouchRipple': enableTouchRipple,
        'enableAmbientLuxSync': enableAmbientLuxSync,
      };

  String toJsonString() => jsonEncode(toJson());
}

class GujaratiLocaleHelper {
  static const _digits = ['૦', '૧', '૨', '૩', '૪', '૫', '૬', '૭', '૮', '૯'];
  static const _weekdays = [
    '',
    'સોમવાર',
    'મંગળવાર',
    'બુધવાર',
    'ગુરુવાર',
    'શુક્રવાર',
    'શનિવાર',
    'રવિવાર',
  ];
  static const _months = [
    '',
    'જાન્યુઆરી',
    'ફેબ્રુઆરી',
    'માર્ચ',
    'એપ્રિલ',
    'મે',
    'જૂન',
    'જુલાઈ',
    'ઓગસ્ટ',
    'સપ્ટેમ્બર',
    'ઓક્ટોબર',
    'નવેમ્બર',
    'ડિસેમ્બર',
  ];

  static String toGujaratiDigits(String input) {
    final sb = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        sb.write(_digits[code - 48]);
      } else {
        sb.writeCharCode(code);
      }
    }
    return sb.toString();
  }

  static String formatGujaratiDate(DateTime dt, String formatPattern) {
    final w = _weekdays[dt.weekday];
    final m = _months[dt.month];
    final d = toGujaratiDigits(dt.day.toString());
    final y = toGujaratiDigits(dt.year.toString());
    if (formatPattern == 'EEEE') return w;
    if (formatPattern == 'MMMM d') return '$d $m';
    if (formatPattern == 'dd MMM yyyy') return '$d $m $y';
    if (formatPattern == 'dd . MM . yyyy') {
      return '${toGujaratiDigits(dt.day.toString().padLeft(2, '0'))} . ${toGujaratiDigits(dt.month.toString().padLeft(2, '0'))} . $y';
    }
    return '$w, $d $m';
  }
}

class SplitGradingLuts {
  static List<double> matrixFor(BackgroundLutPreset preset) {
    switch (preset) {
      case BackgroundLutPreset.none:
        return [
          1, 0, 0, 0, 0,
          0, 1, 0, 0, 0,
          0, 0, 1, 0, 0,
          0, 0, 0, 1, 0,
        ];
      case BackgroundLutPreset.cinematicTealOrange:
        return [
          1.12, 0.04, -0.06, 0, 4,
          -0.02, 1.02, 0.04, 0, 2,
          -0.08, 0.08, 1.15, 0, 8,
          0, 0, 0, 1, 0,
        ];
      case BackgroundLutPreset.moodyMatte:
        return [
          0.88, 0.05, 0.05, 0, 14,
          0.04, 0.88, 0.05, 0, 14,
          0.05, 0.05, 0.92, 0, 18,
          0, 0, 0, 1, 0,
        ];
      case BackgroundLutPreset.goldenHour:
        return [
          1.18, 0.06, 0.0, 0, 10,
          0.04, 1.04, 0.0, 0, 4,
          0.0, 0.0, 0.84, 0, -6,
          0, 0, 0, 1, 0,
        ];
      case BackgroundLutPreset.cyberNeon:
        return [
          1.22, -0.05, 0.14, 0, -4,
          -0.04, 0.96, 0.10, 0, 0,
          0.12, 0.08, 1.30, 0, 12,
          0, 0, 0, 1, 0,
        ];
      case BackgroundLutPreset.noirHighContrast:
        return [
          0.36, 0.71, 0.08, 0, -22,
          0.36, 0.71, 0.08, 0, -22,
          0.36, 0.71, 0.08, 0, -22,
          0, 0, 0, 1, 0,
        ];
      case BackgroundLutPreset.vividPop:
        return [
          1.22, -0.10, -0.10, 0, 4,
          -0.10, 1.22, -0.10, 0, 4,
          -0.10, -0.10, 1.22, 0, 4,
          0, 0, 0, 1, 0,
        ];
    }
  }
}
