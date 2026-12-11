import 'dart:convert';

enum ClockLayoutStyle {
  classicWide,      // 10:07
  stackedGiant,     // 10 over 07 (iconic depth poster)
  magazineOffset,   // staggered 10 / 07
  splitFrame,       // 10 left, 07 right framing subject!
  glassCard,        // refractive frosted pill card
  neonGlow,         // OLED glowing tube
  hollowOutline,    // transparent fill + outline (subject visible through!)
  gradientLuxury,   // 2-tone gradient numerals
  verticalSide,     // editorial side column
  swissMinimal,     // ultra-clean minimal with hairline bar
}

enum DateStylePreset {
  minimalCaps,      // FRIDAY, 11 DECEMBER
  frostedPill,      // glass capsule badge
  accentDivider,    // — FRI • 11 DEC —
  editorialPair,    // BIG DAY + small date
  outlinedTag,      // sharp gallery border tag
  hidden,           // hide date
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
  final String originalImagePath; // EXIF-normalized upright JPEG path
  final String foregroundCutoutPath;
  final String depthMapPath;
  final String depthEngineUsed;
  final int imageWidth;
  final int imageHeight;
  final SubjectBounds subjectBounds;
  final List<String> detectedLabels;
  final String detectedArchetype;

  // Clock Layer Order (SOLVES: "object hides clock in portrait, bring clock front")
  final bool clockInFront; // true = clock ABOVE subject, false = 3D depth BEHIND subject
  final bool enableDepthOcclusion;

  // Clock Style, Typography & Placement
  final ClockLayoutStyle clockLayout;
  final String fontFamily;
  final String? customFontPath;
  final double clockScale;
  final double clockOffsetX;
  final double clockOffsetY;
  final double clockStretchY;
  final double clockLetterSpacing;
  final bool is24HourFormat;
  final int clockPrimaryColor;
  final int clockAccentColor;
  final double clockOpacity;
  final double clockGlassBlur;
  final double clockOutlineWidth;
  final double clockShadowStrength;

  // Date Styles & Controls
  final DateStylePreset dateStyle;
  final DatePosition datePosition;
  final String dateFormat;
  final double dateScale;
  final int dateColor;

  // Independent Background & Subject Zoom / Resize / Pan Controls
  final double bgZoom;         // 0.85 .. 2.5
  final double bgOffsetX;      // -0.45 .. 0.45
  final double bgOffsetY;      // -0.45 .. 0.45
  final double subjectScale;   // 0.55 .. 1.85 (independent subject zoom in/out!)
  final double subjectOffsetX; // -0.45 .. 0.45
  final double subjectOffsetY; // -0.45 .. 0.45

  // Optional Frame / Border
  final FrameStylePreset frameStyle;
  final int frameColor;
  final double frameThickness; // 0.5 .. 3.0

  // Split Grading & Blur
  final BackgroundLutPreset backgroundLut;
  final double backgroundBlurSigma; // 0 .. 28 manual bokeh
  final double backgroundDimming;   // 0 .. 0.65
  final double subjectVibrance;     // 0.5 .. 1.6
  final double subjectExposure;     // -0.3 .. 0.3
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
    this.imageHeight = 2340,
    required this.subjectBounds,
    this.detectedLabels = const [],
    this.detectedArchetype = 'Creative Studio',
    this.clockInFront = false,
    this.enableDepthOcclusion = true,
    this.clockLayout = ClockLayoutStyle.classicWide,
    this.fontFamily = 'Playfair Display',
    this.customFontPath,
    this.clockScale = 1.0,
    this.clockOffsetX = 0.0,
    this.clockOffsetY = 0.14,
    this.clockStretchY = 1.0,
    this.clockLetterSpacing = -2.0,
    this.is24HourFormat = false,
    this.clockPrimaryColor = 0xFFFFFFFF,
    this.clockAccentColor = 0xFFE8D5B7,
    this.clockOpacity = 0.96,
    this.clockGlassBlur = 0.0,
    this.clockOutlineWidth = 0.0,
    this.clockShadowStrength = 0.30,
    this.dateStyle = DateStylePreset.minimalCaps,
    this.datePosition = DatePosition.aboveClock,
    this.dateFormat = 'EEEE, d MMMM',
    this.dateScale = 1.0,
    this.dateColor = 0xFFE8D5B7,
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
    this.backgroundDimming = 0.08,
    this.subjectVibrance = 1.08,
    this.subjectExposure = 0.0,
    this.subjectRimGlowColor = 0xFFFFFFFF,
    this.subjectRimGlowIntensity = 0.22,
    this.parallaxStrength = 0.72,
    this.relightingIntensity = 0.62,
    this.atmosphericFogIntensity = 0.28,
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
    String? fontFamily,
    String? customFontPath,
    bool clearCustomFont = false,
    double? clockScale,
    double? clockOffsetX,
    double? clockOffsetY,
    double? clockStretchY,
    double? clockLetterSpacing,
    bool? is24HourFormat,
    int? clockPrimaryColor,
    int? clockAccentColor,
    double? clockOpacity,
    double? clockGlassBlur,
    double? clockOutlineWidth,
    double? clockShadowStrength,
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
      fontFamily: fontFamily ?? this.fontFamily,
      customFontPath:
          clearCustomFont ? null : (customFontPath ?? this.customFontPath),
      clockScale: clockScale ?? this.clockScale,
      clockOffsetX: clockOffsetX ?? this.clockOffsetX,
      clockOffsetY: clockOffsetY ?? this.clockOffsetY,
      clockStretchY: clockStretchY ?? this.clockStretchY,
      clockLetterSpacing: clockLetterSpacing ?? this.clockLetterSpacing,
      is24HourFormat: is24HourFormat ?? this.is24HourFormat,
      clockPrimaryColor: clockPrimaryColor ?? this.clockPrimaryColor,
      clockAccentColor: clockAccentColor ?? this.clockAccentColor,
      clockOpacity: clockOpacity ?? this.clockOpacity,
      clockGlassBlur: clockGlassBlur ?? this.clockGlassBlur,
      clockOutlineWidth: clockOutlineWidth ?? this.clockOutlineWidth,
      clockShadowStrength: clockShadowStrength ?? this.clockShadowStrength,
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
        'fontFamily': fontFamily,
        'customFontPath': customFontPath,
        'clockScale': clockScale,
        'clockOffsetX': clockOffsetX,
        'clockOffsetY': clockOffsetY,
        'clockStretchY': clockStretchY,
        'clockLetterSpacing': clockLetterSpacing,
        'is24HourFormat': is24HourFormat,
        'clockPrimaryColor': clockPrimaryColor,
        'clockAccentColor': clockAccentColor,
        'clockOpacity': clockOpacity,
        'clockGlassBlur': clockGlassBlur,
        'clockOutlineWidth': clockOutlineWidth,
        'clockShadowStrength': clockShadowStrength,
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
