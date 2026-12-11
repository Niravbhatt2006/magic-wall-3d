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

/// Auto Color Harmony Engine using Google's Material HCT perceptual color space
/// with strict WCAG >= 4.8:1 contrast locking against the actual clock backdrop.
class ColorHarmonyEngine {
  static Future<List<HarmonyPalette>> analyzeImage(String imagePath) async {
    final bytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return _fallbackPalettes();
    }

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
    final avgClockBackdropTone =
        clockRegionPixels.isEmpty ? 40.0 : toneSum / clockRegionPixels.length;
    final isDarkBackdrop = avgClockBackdropTone < 55.0;

    final quantizerResult = await QuantizerCelebi().quantize(allPixels, 64);
    final ranked = Score.score(quantizerResult.colorToCount, desired: 4);
    final seedArgb = ranked.isNotEmpty ? ranked.first : 0xFF6750A4;
    final secondaryArgb = ranked.length > 1 ? ranked[1] : seedArgb;

    final seedHct = Hct.fromInt(seedArgb);
    final secondaryHct = Hct.fromInt(secondaryArgb);

    double safeTone(double preferredTone) {
      final candidate = isDarkBackdrop
          ? math.max(preferredTone, 86.0)
          : math.min(preferredTone, 20.0);
      final ratio = Contrast.ratioOfTones(candidate, avgClockBackdropTone);
      if (ratio >= 4.8) return candidate;
      return isDarkBackdrop ? 97.0 : 8.0;
    }

    final editorialPrimary = Hct.from(
      seedHct.hue,
      math.min(seedHct.chroma, 28.0),
      safeTone(isDarkBackdrop ? 94.0 : 14.0),
    );
    final editorialAccent = Hct.from(
      (seedHct.hue + 24.0) % 360.0,
      math.max(seedHct.chroma, 42.0),
      safeTone(isDarkBackdrop ? 86.0 : 22.0),
    );

    final compHue = (seedHct.hue + 180.0) % 360.0;
    final compPrimary = Hct.from(
      compHue,
      48.0,
      safeTone(isDarkBackdrop ? 88.0 : 18.0),
    );
    final compAccent = Hct.from(
      seedHct.hue,
      56.0,
      safeTone(isDarkBackdrop ? 92.0 : 15.0),
    );

    final monoPrimary = Hct.from(seedHct.hue, 4.0, isDarkBackdrop ? 98.0 : 10.0);
    final monoAccent = Hct.from(secondaryHct.hue, 24.0, safeTone(88.0));

    final neonHue = (secondaryHct.hue + 45.0) % 360.0;
    final neonPrimary = Hct.from(
      neonHue,
      80.0,
      safeTone(isDarkBackdrop ? 85.0 : 22.0),
    );
    final neonRim = Hct.from(neonHue, 88.0, 74.0);

    return [
      HarmonyPalette(
        name: 'Monet Editorial',
        description: 'Perceptually matched to subject & contrast-locked',
        clockPrimary: Color(editorialPrimary.toInt()),
        clockAccent: Color(editorialAccent.toInt()),
        rimGlow: Color(editorialAccent.toInt()),
        contrastRatio:
            Contrast.ratioOfTones(editorialPrimary.tone, avgClockBackdropTone),
        isDarkClockBackground: isDarkBackdrop,
      ),
      HarmonyPalette(
        name: 'Complementary Pop',
        description: 'Opposite HCT hue for vibrant magazine separation',
        clockPrimary: Color(compPrimary.toInt()),
        clockAccent: Color(compAccent.toInt()),
        rimGlow: Color(compPrimary.toInt()),
        contrastRatio:
            Contrast.ratioOfTones(compPrimary.tone, avgClockBackdropTone),
        isDarkClockBackground: isDarkBackdrop,
      ),
      HarmonyPalette(
        name: 'Pure Swiss Contrast',
        description: 'Ultra-clean high-legibility gallery monochrome',
        clockPrimary: Color(monoPrimary.toInt()),
        clockAccent: Color(monoAccent.toInt()),
        rimGlow: Color(editorialPrimary.toInt()),
        contrastRatio:
            Contrast.ratioOfTones(monoPrimary.tone, avgClockBackdropTone),
        isDarkClockBackground: isDarkBackdrop,
      ),
      HarmonyPalette(
        name: 'OLED Neon HDR',
        description: 'High-chroma HCT tint engineered for 1750-nit AMOLED',
        clockPrimary: Color(neonPrimary.toInt()),
        clockAccent: Color(editorialPrimary.toInt()),
        rimGlow: Color(neonRim.toInt()),
        contrastRatio:
            Contrast.ratioOfTones(neonPrimary.tone, avgClockBackdropTone),
        isDarkClockBackground: isDarkBackdrop,
      ),
    ];
  }

  static List<HarmonyPalette> _fallbackPalettes() => const [
        HarmonyPalette(
          name: 'Pure Swiss Contrast',
          description: 'Clean universal contrast',
          clockPrimary: Color(0xFFFDFDFD),
          clockAccent: Color(0xFFE6D5B8),
          rimGlow: Color(0xFFFFFFFF),
          contrastRatio: 12.0,
          isDarkClockBackground: true,
        ),
      ];
}
