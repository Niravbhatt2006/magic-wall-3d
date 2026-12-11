import 'dart:convert';

enum ClockStylePreset {
  editorialSerif,
  frostedGlass,
  adaptiveStretch,
  minimalGeometric,
  brutalistOutline,
  customTtf,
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
  final String depthMapPath; // Continuous 2.5D depth map (Depth Anything V2 or ML Kit synthesized)
  final String depthEngineUsed; // "DepthAnythingV2-NPU" or "MLKit-ContinuousDepth"
  final SubjectBounds subjectBounds;
  final List<String> detectedLabels;
  final String detectedArchetype;

  // Typography & Clock Placement
  final ClockStylePreset clockPreset;
  final String fontFamily;
  final String? customFontPath;
  final double clockScale;
  final double clockOffsetX;
  final double clockOffsetY;
  final double clockStretchY;
  final double clockLetterSpacing;
  final String dateFormat;
  final bool is24HourFormat;

  // Color Harmony & Refractive Glass Effects
  final int clockPrimaryColor;
  final int clockAccentColor;
  final double clockOpacity;
  final double clockGlassBlur;
  final double clockOutlineWidth;
  final double clockShadowStrength;

  // Split Grading (Background vs Foreground)
  final BackgroundLutPreset backgroundLut;
  final double backgroundBlurSigma;
  final double backgroundDimming;
  final double subjectVibrance;
  final double subjectExposure;
  final int subjectRimGlowColor;
  final double subjectRimGlowIntensity;

  // v2.0 Next-Gen 2.5D GPU Shader Controls
  final double parallaxStrength; // Continuous 8-step POM strength
  final double relightingIntensity; // 3D normal-map virtual studio light
  final double atmosphericFogIntensity; // Depth-tested volumetric mist
  final bool enableUltraHdrGainMap; // ISO 21496-1 1750-nit selective HDR export
  final bool enableTouchRipple; // Interactive touch & S-Pen wave shader
  final bool enableAmbientLuxSync; // Room-light reactive relighting
  final bool enableDepthOcclusion;

  const DepthWallpaperConfig({
    required this.originalImagePath,
    required this.foregroundCutoutPath,
    required this.depthMapPath,
    this.depthEngineUsed = 'MLKit-ContinuousDepth',
    required this.subjectBounds,
    this.detectedLabels = const [],
    this.detectedArchetype = 'Editorial',
    this.clockPreset = ClockStylePreset.editorialSerif,
    this.fontFamily = 'Playfair Display',
    this.customFontPath,
    this.clockScale = 1.0,
    this.clockOffsetX = 0.0,
    this.clockOffsetY = 0.16,
    this.clockStretchY = 1.0,
    this.clockLetterSpacing = -2.0,
    this.dateFormat = 'EEEE, d MMMM',
    this.is24HourFormat = false,
    this.clockPrimaryColor = 0xFFFFFFFF,
    this.clockAccentColor = 0xFFE8D5B7,
    this.clockOpacity = 0.94,
    this.clockGlassBlur = 0.0,
    this.clockOutlineWidth = 0.0,
    this.clockShadowStrength = 0.25,
    this.backgroundLut = BackgroundLutPreset.none,
    this.backgroundBlurSigma = 0.0,
    this.backgroundDimming = 0.08,
    this.subjectVibrance = 1.08,
    this.subjectExposure = 0.0,
    this.subjectRimGlowColor = 0xFFFFFFFF,
    this.subjectRimGlowIntensity = 0.25,
    this.parallaxStrength = 0.75,
    this.relightingIntensity = 0.65,
    this.atmosphericFogIntensity = 0.35,
    this.enableUltraHdrGainMap = true,
    this.enableTouchRipple = true,
    this.enableAmbientLuxSync = true,
    this.enableDepthOcclusion = true,
  });

  DepthWallpaperConfig copyWith({
    String? originalImagePath,
    String? foregroundCutoutPath,
    String? depthMapPath,
    String? depthEngineUsed,
    SubjectBounds? subjectBounds,
    List<String>? detectedLabels,
    String? detectedArchetype,
    ClockStylePreset? clockPreset,
    String? fontFamily,
    String? customFontPath,
    bool clearCustomFont = false,
    double? clockScale,
    double? clockOffsetX,
    double? clockOffsetY,
    double? clockStretchY,
    double? clockLetterSpacing,
    String? dateFormat,
    bool? is24HourFormat,
    int? clockPrimaryColor,
    int? clockAccentColor,
    double? clockOpacity,
    double? clockGlassBlur,
    double? clockOutlineWidth,
    double? clockShadowStrength,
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
    bool? enableDepthOcclusion,
  }) {
    return DepthWallpaperConfig(
      originalImagePath: originalImagePath ?? this.originalImagePath,
      foregroundCutoutPath: foregroundCutoutPath ?? this.foregroundCutoutPath,
      depthMapPath: depthMapPath ?? this.depthMapPath,
      depthEngineUsed: depthEngineUsed ?? this.depthEngineUsed,
      subjectBounds: subjectBounds ?? this.subjectBounds,
      detectedLabels: detectedLabels ?? this.detectedLabels,
      detectedArchetype: detectedArchetype ?? this.detectedArchetype,
      clockPreset: clockPreset ?? this.clockPreset,
      fontFamily: fontFamily ?? this.fontFamily,
      customFontPath:
          clearCustomFont ? null : (customFontPath ?? this.customFontPath),
      clockScale: clockScale ?? this.clockScale,
      clockOffsetX: clockOffsetX ?? this.clockOffsetX,
      clockOffsetY: clockOffsetY ?? this.clockOffsetY,
      clockStretchY: clockStretchY ?? this.clockStretchY,
      clockLetterSpacing: clockLetterSpacing ?? this.clockLetterSpacing,
      dateFormat: dateFormat ?? this.dateFormat,
      is24HourFormat: is24HourFormat ?? this.is24HourFormat,
      clockPrimaryColor: clockPrimaryColor ?? this.clockPrimaryColor,
      clockAccentColor: clockAccentColor ?? this.clockAccentColor,
      clockOpacity: clockOpacity ?? this.clockOpacity,
      clockGlassBlur: clockGlassBlur ?? this.clockGlassBlur,
      clockOutlineWidth: clockOutlineWidth ?? this.clockOutlineWidth,
      clockShadowStrength: clockShadowStrength ?? this.clockShadowStrength,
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
      enableDepthOcclusion: enableDepthOcclusion ?? this.enableDepthOcclusion,
    );
  }

  Map<String, dynamic> toJson() => {
        'originalImagePath': originalImagePath,
        'foregroundCutoutPath': foregroundCutoutPath,
        'depthMapPath': depthMapPath,
        'depthEngineUsed': depthEngineUsed,
        'subjectBounds': subjectBounds.toJson(),
        'detectedLabels': detectedLabels,
        'detectedArchetype': detectedArchetype,
        'clockPreset': clockPreset.name,
        'fontFamily': fontFamily,
        'customFontPath': customFontPath,
        'clockScale': clockScale,
        'clockOffsetX': clockOffsetX,
        'clockOffsetY': clockOffsetY,
        'clockStretchY': clockStretchY,
        'clockLetterSpacing': clockLetterSpacing,
        'dateFormat': dateFormat,
        'is24HourFormat': is24HourFormat,
        'clockPrimaryColor': clockPrimaryColor,
        'clockAccentColor': clockAccentColor,
        'clockOpacity': clockOpacity,
        'clockGlassBlur': clockGlassBlur,
        'clockOutlineWidth': clockOutlineWidth,
        'clockShadowStrength': clockShadowStrength,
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
        'enableDepthOcclusion': enableDepthOcclusion,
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
