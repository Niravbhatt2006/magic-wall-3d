import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:material_color_utilities/material_color_utilities.dart';

class HarmonyPalette {
  final String name;
  final String description;
  final Color clockPrimary;
  final Color clockAccent;
  final Color rimGlow;
  final double contrastRatio;
  final bool isDarkClockBackground;

  const HarmonyPalette({
    required this.name,
    required this.description,
    required this.clockPrimary,
    required this.clockAccent,
    required this.rimGlow,
    required this.contrastRatio,
    required this.isDarkClockBackground,
  });
}

class ColorHarmonyEngine {
  static const List<Color> manualSwatches = [
    Color(0xFFFFFFFF),
    Color(0xFF111216),
    Color(0xFFFFD54F),
    Color(0xFFFF8A65),
    Color(0xFFFF4081),
    Color(0xFFEA80FC),
    Color(0xFF7C4DFF),
    Color(0xFF40C4FF),
    Color(0xFF64FFDA),
    Color(0xFF69F0AE),
    Color(0xFFE8D5B7),
    Color(0xFFC5CAE9),
    Color(0xFFFFAB91),
    Color(0xFFCFD8DC),
    Color(0xFFD50000),
    Color(0xFF00E5FF),
  ];

  static Future<List<HarmonyPalette>> analyzeImage(String imagePath) async {
    final bytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return _fallbackPalettes();

    final thumb = img.copyResize(decoded, width: 96);
    final allPixels = <int>[];
    final clockRegionPixels = <int>[];
    final clockTop = (thumb.height * 0.08).round();
    final clockBottom = (thumb.height * 0.38).round();

    for (int y = 0; y < thumb.height; y++) {
      for (int x = 0; x < thumb.width; x++) {
        final p = thumb.getPixel(x, y);
        final argb = (0xFF << 24) |
            ((p.r.toInt() & 0xFF) << 16) |
            ((p.g.toInt() & 0xFF) << 8) |
            (p.b.toInt() & 0xFF);
        allPixels.add(argb);
        if (y >= clockTop && y <= clockBottom) {
          clockRegionPixels.add(argb);
        }
      }
    }

    double toneSum = 0;
    for (final argb in clockRegionPixels) {
      toneSum += Hct.fromInt(argb).tone;
    }
    final avgTone =
        clockRegionPixels.isEmpty ? 40.0 : toneSum / clockRegionPixels.length;
    final isDark = avgTone < 55.0;

    final quant = await QuantizerCelebi().quantize(allPixels, 64);
    final ranked = Score.score(quant.colorToCount, desired: 4);
    final seedHct = Hct.fromInt(ranked.isNotEmpty ? ranked.first : 0xFF6750A4);
    final secHct =
        Hct.fromInt(ranked.length > 1 ? ranked[1] : seedHct.toInt());

    double safeTone(double preferred) {
      final candidate =
          isDark ? math.max(preferred, 86.0) : math.min(preferred, 20.0);
      if (Contrast.ratioOfTones(candidate, avgTone) >= 4.8) return candidate;
      return isDark ? 97.0 : 8.0;
    }

    final editorialP =
        Hct.from(seedHct.hue, math.min(seedHct.chroma, 28.0), safeTone(isDark ? 94.0 : 14.0));
    final editorialA = Hct.from(
        (seedHct.hue + 24.0) % 360.0, math.max(seedHct.chroma, 42.0), safeTone(isDark ? 86.0 : 22.0));

    final compHue = (seedHct.hue + 180.0) % 360.0;
    final compP = Hct.from(compHue, 50.0, safeTone(isDark ? 88.0 : 18.0));
    final compA = Hct.from(seedHct.hue, 56.0, safeTone(isDark ? 92.0 : 15.0));

    final monoP = Hct.from(seedHct.hue, 4.0, isDark ? 98.0 : 10.0);
    final monoA = Hct.from(secHct.hue, 24.0, safeTone(88.0));

    final neonHue = (secHct.hue + 45.0) % 360.0;
    final neonP = Hct.from(neonHue, 80.0, safeTone(isDark ? 85.0 : 22.0));
    final neonRim = Hct.from(neonHue, 88.0, 74.0);

    return [
      HarmonyPalette(
        name: 'Monet Editorial',
        description: 'Matched to subject & WCAG contrast-locked',
        clockPrimary: Color(editorialP.toInt()),
        clockAccent: Color(editorialA.toInt()),
        rimGlow: Color(editorialA.toInt()),
        contrastRatio: Contrast.ratioOfTones(editorialP.tone, avgTone),
        isDarkClockBackground: isDark,
      ),
      HarmonyPalette(
        name: 'Complementary Pop',
        description: 'Opposite HCT hue for magazine separation',
        clockPrimary: Color(compP.toInt()),
        clockAccent: Color(compA.toInt()),
        rimGlow: Color(compP.toInt()),
        contrastRatio: Contrast.ratioOfTones(compP.tone, avgTone),
        isDarkClockBackground: isDark,
      ),
      HarmonyPalette(
        name: 'Pure Swiss',
        description: 'Crisp high-legibility monochrome',
        clockPrimary: Color(monoP.toInt()),
        clockAccent: Color(monoA.toInt()),
        rimGlow: Color(editorialP.toInt()),
        contrastRatio: Contrast.ratioOfTones(monoP.tone, avgTone),
        isDarkClockBackground: isDark,
      ),
      HarmonyPalette(
        name: 'OLED Neon HDR',
        description: 'High-chroma glow for AMOLED',
        clockPrimary: Color(neonP.toInt()),
        clockAccent: Color(editorialP.toInt()),
        rimGlow: Color(neonRim.toInt()),
        contrastRatio: Contrast.ratioOfTones(neonP.tone, avgTone),
        isDarkClockBackground: isDark,
      ),
    ];
  }

  static List<HarmonyPalette> _fallbackPalettes() => const [
        HarmonyPalette(
          name: 'Pure Swiss',
          description: 'Universal contrast',
          clockPrimary: Color(0xFFFDFDFD),
          clockAccent: Color(0xFFE6D5B8),
          rimGlow: Color(0xFFFFFFFF),
          contrastRatio: 12.0,
          isDarkClockBackground: true,
        ),
      ];
}
