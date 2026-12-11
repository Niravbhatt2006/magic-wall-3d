import '../models/depth_wallpaper_config.dart';
import 'color_harmony_engine.dart';

class MasterpieceSuggestion {
  final String title;
  final String subtitle;
  final String badge;
  final DepthWallpaperConfig config;

  const MasterpieceSuggestion({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.config,
  });
}

class SmartSuggestionWizard {
  static String detectArchetype(List<String> labels) {
    final lower = labels.map((e) => e.toLowerCase()).toSet();
    if (lower.any((l) =>
        l.contains('car') ||
        l.contains('vehicle') ||
        l.contains('motorcycle') ||
        l.contains('wheel') ||
        l.contains('scooter'))) {
      return 'Motorsport & Machine';
    }
    if (lower.any((l) =>
        l.contains('person') ||
        l.contains('face') ||
        l.contains('smile') ||
        l.contains('portrait') ||
        l.contains('fashion') ||
        l.contains('hair'))) {
      return 'Portrait & Editorial';
    }
    if (lower.any((l) =>
        l.contains('dog') ||
        l.contains('cat') ||
        l.contains('pet') ||
        l.contains('animal') ||
        l.contains('bird'))) {
      return 'Pet & Wildlife';
    }
    if (lower.any((l) =>
        l.contains('mountain') ||
        l.contains('sky') ||
        l.contains('nature') ||
        l.contains('tree') ||
        l.contains('flower') ||
        l.contains('plant'))) {
      return 'Nature & Scenic';
    }
    if (lower.any((l) =>
        l.contains('building') ||
        l.contains('skyscraper') ||
        l.contains('architecture') ||
        l.contains('city') ||
        l.contains('neon'))) {
      return 'Architecture & Urban';
    }
    return 'Creative Studio';
  }

  static double computeIdealClockY(SubjectBounds bounds) {
    return (bounds.top - 0.11).clamp(0.08, 0.30);
  }

  static List<MasterpieceSuggestion> generateSuggestions({
    required String originalImagePath,
    required String foregroundCutoutPath,
    required String depthMapPath,
    required String depthEngineUsed,
    required SubjectBounds subjectBounds,
    required List<String> labels,
    required List<HarmonyPalette> palettes,
  }) {
    final archetype = detectArchetype(labels);
    final idealY = computeIdealClockY(subjectBounds);
    final p0 = palettes.isNotEmpty ? palettes[0] : null;
    final p1 = palettes.length > 1 ? palettes[1] : p0;
    final p2 = palettes.length > 2 ? palettes[2] : p0;
    final p3 = palettes.length > 3 ? palettes[3] : p0;

    final base = DepthWallpaperConfig(
      originalImagePath: originalImagePath,
      foregroundCutoutPath: foregroundCutoutPath,
      depthMapPath: depthMapPath,
      depthEngineUsed: depthEngineUsed,
      subjectBounds: subjectBounds,
      detectedLabels: labels,
      detectedArchetype: archetype,
      clockOffsetY: idealY,
    );

    final heroConfig = _buildHeroForArchetype(archetype, base, p0, p1);

    final frostedConfig = base.copyWith(
      clockPreset: ClockStylePreset.frostedGlass,
      fontFamily: 'Outfit',
      clockScale: 1.08,
      clockStretchY: 1.12,
      clockLetterSpacing: -3.0,
      clockPrimaryColor: (p2 ?? p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
      clockOpacity: 0.76,
      clockGlassBlur: 14.0,
      clockOutlineWidth: 1.6,
      backgroundLut: BackgroundLutPreset.moodyMatte,
      backgroundBlurSigma: 5.0,
      backgroundDimming: 0.12,
      subjectVibrance: 1.16,
      subjectRimGlowColor: (p0)?.rimGlow.toARGB32() ?? 0xFFFFFFFF,
      subjectRimGlowIntensity: 0.40,
      parallaxStrength: 0.88,
      relightingIntensity: 0.82,
      atmosphericFogIntensity: 0.55,
    );

    final headroom = subjectBounds.top.clamp(0.15, 0.45);
    final autoStretch = (1.0 + (headroom - 0.15) * 1.4).clamp(1.05, 1.50);

    final adaptiveConfig = base.copyWith(
      clockPreset: ClockStylePreset.adaptiveStretch,
      fontFamily: 'Anton',
      clockScale: 1.14,
      clockStretchY: autoStretch,
      clockLetterSpacing: 1.5,
      clockPrimaryColor: (p3 ?? p1 ?? p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p1 ?? p0)?.clockAccent.toARGB32() ?? 0xFFFFC107,
      clockOpacity: 0.96,
      clockOutlineWidth: 0.0,
      backgroundLut: archetype == 'Architecture & Urban'
          ? BackgroundLutPreset.cyberNeon
          : BackgroundLutPreset.cinematicTealOrange,
      backgroundBlurSigma: 3.5,
      backgroundDimming: 0.14,
      subjectVibrance: 1.20,
      subjectRimGlowColor: (p3 ?? p0)?.rimGlow.toARGB32() ?? 0xFFFFFFFF,
      subjectRimGlowIntensity: 0.50,
      parallaxStrength: 0.80,
      relightingIntensity: 0.70,
      atmosphericFogIntensity: 0.42,
    );

    return [
      MasterpieceSuggestion(
        title: '$archetype 2.5D Studio',
        subtitle: 'Auto-matched typography, 3D normal relighting & HCT lock',
        badge: 'AI TOP PICK',
        config: heroConfig,
      ),
      MasterpieceSuggestion(
        title: 'Refractive Glass & Volumetric Mist',
        subtitle: 'Translucent glass clock + max 2.5D tilt + ambient lux shimmer',
        badge: 'NEXT-GEN 3D',
        config: frostedConfig,
      ),
      MasterpieceSuggestion(
        title: 'OLED HDR Magazine Poster',
        subtitle: 'Adaptive stretch headline + Ultra HDR gain-map boost',
        badge: 'ULTRA HDR',
        config: adaptiveConfig,
      ),
    ];
  }

  static DepthWallpaperConfig _buildHeroForArchetype(
    String archetype,
    DepthWallpaperConfig base,
    HarmonyPalette? p0,
    HarmonyPalette? p1,
  ) {
    switch (archetype) {
      case 'Motorsport & Machine':
        return base.copyWith(
          clockPreset: ClockStylePreset.brutalistOutline,
          fontFamily: 'Syne',
          clockScale: 1.12,
          clockLetterSpacing: -1.0,
          clockPrimaryColor: (p1 ?? p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
          clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFFF5722,
          clockOutlineWidth: 2.2,
          backgroundLut: BackgroundLutPreset.cinematicTealOrange,
          backgroundBlurSigma: 3.5,
          subjectVibrance: 1.22,
          parallaxStrength: 0.85,
          relightingIntensity: 0.85,
          atmosphericFogIntensity: 0.38,
        );
      case 'Portrait & Editorial':
        return base.copyWith(
          clockPreset: ClockStylePreset.editorialSerif,
          fontFamily: 'Playfair Display',
          clockScale: 1.06,
          clockLetterSpacing: -3.5,
          clockPrimaryColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
          clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFEAD7B7,
          backgroundLut: BackgroundLutPreset.goldenHour,
          backgroundBlurSigma: 5.5,
          backgroundDimming: 0.08,
          subjectVibrance: 1.12,
          parallaxStrength: 0.72,
          relightingIntensity: 0.65,
          atmosphericFogIntensity: 0.30,
        );
      case 'Architecture & Urban':
        return base.copyWith(
          clockPreset: ClockStylePreset.minimalGeometric,
          fontFamily: 'Space Grotesk',
          clockScale: 1.04,
          clockLetterSpacing: -4.0,
          clockPrimaryColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
          clockAccentColor: (p1 ?? p0)?.clockAccent.toARGB32() ?? 0xFF64FFDA,
          backgroundLut: BackgroundLutPreset.noirHighContrast,
          backgroundBlurSigma: 2.0,
          subjectVibrance: 1.18,
          parallaxStrength: 0.78,
          relightingIntensity: 0.75,
          atmosphericFogIntensity: 0.45,
        );
      default:
        return base.copyWith(
          clockPreset: ClockStylePreset.editorialSerif,
          fontFamily: 'Cinzel',
          clockScale: 1.05,
          clockLetterSpacing: 1.0,
          clockPrimaryColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
          clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
          backgroundLut: BackgroundLutPreset.vividPop,
          backgroundBlurSigma: 4.0,
          subjectVibrance: 1.14,
          parallaxStrength: 0.76,
          relightingIntensity: 0.68,
          atmosphericFogIntensity: 0.35,
        );
    }
  }
}
