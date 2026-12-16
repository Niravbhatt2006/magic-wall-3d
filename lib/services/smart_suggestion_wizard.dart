import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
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
        l.contains('bear') ||
        l.contains('panda') ||
        l.contains('toy'))) {
      return '3D Character & Cute';
    }
    if (lower.any((l) =>
        l.contains('mountain') ||
        l.contains('sky') ||
        l.contains('nature') ||
        l.contains('tree') ||
        l.contains('flower'))) {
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
    return 'DepthPix Studio';
  }

  static List<MasterpieceSuggestion> generateLocalSuggestions({
    required String originalImagePath,
    required String foregroundCutoutPath,
    required String depthMapPath,
    required String depthEngineUsed,
    required int imageWidth,
    required int imageHeight,
    required SubjectBounds subjectBounds,
    required List<String> labels,
    required List<HarmonyPalette> palettes,
  }) {
    final archetype = detectArchetype(labels);
    final p0 = palettes.isNotEmpty ? palettes[0] : null;
    final p1 = palettes.length > 1 ? palettes[1] : p0;
    final p2 = palettes.length > 2 ? palettes[2] : p0;

    final highSubject = subjectBounds.top < 0.22;

    final base = DepthWallpaperConfig(
      originalImagePath: originalImagePath,
      foregroundCutoutPath: foregroundCutoutPath,
      depthMapPath: depthMapPath,
      depthEngineUsed: depthEngineUsed,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      subjectBounds: subjectBounds,
      detectedLabels: labels,
      detectedArchetype: archetype,
    );

    // 1. Signature DepthPix Bubble Stacked (White + Yellow + Thick Black Outline + Ribbon!)
    final depthpixSignature = base.copyWith(
      clockInFront: false,
      clockLayout: ClockLayoutStyle.depthpixBubbleStacked,
      fontFamily: 'Fredoka',
      clockWeight: 800,
      clockScale: 1.28,
      clockStretchY: 1.06,
      clockOffsetY: 0.08,
      clockPrimaryColor: 0xFFFFFFFF,
      clockAccentColor: 0xFFFFEA00,
      clockOutlineColor: 0xFF111111,
      clockOutlineWidth: 4.5,
      clockRibbonEnabled: true,
      clockRibbonColor: 0xFF8C7A2B,
      clockRibbonOpacity: 0.26,
      clockRibbonWidth: 0.56,
      dateStyle: DateStylePreset.comicItalic,
      datePosition: DatePosition.aboveClock,
      dateFormat: 'dd MMM yyyy',
      dateColor: 0xFF111111,
      dateScale: 1.15,
      subjectScale: highSubject ? 0.90 : 1.0,
      subjectOffsetY: highSubject ? 0.12 : 0.0,
      backgroundBlurSigma: 0.0,
      backgroundDimming: 0.0,
      parallaxStrength: 0.72,
      relightingIntensity: 0.25,
      atmosphericFogIntensity: 0.0,
    );

    // 2. DepthPix Clean Comic (No Ribbon, Pure Background + Stacked Outlined Clock)
    final depthpixClean = depthpixSignature.copyWith(
      clockRibbonEnabled: false,
      fontFamily: 'Titan One',
      clockPrimaryColor: 0xFFFFFFFF,
      clockAccentColor: (p1 ?? p0)?.clockAccent.toARGB32() ?? 0xFFFFEA00,
      dateColor: (p0)?.isDarkClockBackground == true ? 0xFFFFFFFF : 0xFF111111,
    );

    // 3. iPhone Long Stretch 3D
    final iphoneLong = base.copyWith(
      clockInFront: false,
      clockLayout: ClockLayoutStyle.iphoneLongStretch,
      fontFamily: 'Inter',
      clockWeight: 600,
      clockScale: 1.08,
      clockStretchY: 1.92,
      clockOffsetY: 0.12,
      clockOpacity: 0.92,
      clockOutlineWidth: 0.0,
      clockRibbonEnabled: false,
      clockPrimaryColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
      dateColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
      dateStyle: DateStylePreset.minimalCaps,
      dateFormat: 'EEEE, d MMMM',
      backgroundBlurSigma: 2.5,
    );

    // 4. iPhone Liquid Glass Big
    final iphoneGlass = base.copyWith(
      clockInFront: highSubject,
      clockLayout: ClockLayoutStyle.iphoneLiquidGlass,
      fontFamily: 'Nunito',
      clockWeight: 800,
      clockScale: 1.24,
      clockStretchY: 1.25,
      clockOffsetY: 0.11,
      clockOpacity: 0.76,
      clockOutlineWidth: 1.5,
      clockRibbonEnabled: false,
      clockPrimaryColor: (p2 ?? p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
      dateColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      dateStyle: DateStylePreset.frostedPill,
      backgroundBlurSigma: 4.5,
    );

    // 5. ગુજરાતી (Gujarati) Bold DepthPix Stacked!
    final gujaratiStacked = base.copyWith(
      clockInFront: false,
      clockLayout: ClockLayoutStyle.depthpixBubbleStacked,
      clockScript: ClockScriptMode.gujarati,
      fontFamily: 'Baloo Bhai 2',
      clockWeight: 800,
      clockScale: 1.24,
      clockStretchY: 1.05,
      clockOffsetY: 0.09,
      clockPrimaryColor: 0xFFFFFFFF,
      clockAccentColor: 0xFFFFEA00,
      clockOutlineColor: 0xFF111111,
      clockOutlineWidth: 4.0,
      clockRibbonEnabled: false,
      dateStyle: DateStylePreset.frostedPill,
      dateColor: 0xFFFFFFFF,
      backgroundBlurSigma: 2.0,
    );

    return [
      MasterpieceSuggestion(
        title: 'DepthPix Stacked Outline',
        subtitle: 'White/Yellow stacked bold clock + black outline + ribbon behind subject',
        badge: 'DEPTHPIX',
        config: depthpixSignature,
      ),
      MasterpieceSuggestion(
        title: 'DepthPix Clean Poster',
        subtitle: 'No backdrop ribbon — crisp outlined comic digits over clean scene',
        badge: 'CLEAN',
        config: depthpixClean,
      ),
      MasterpieceSuggestion(
        title: 'iPhone Long Stretch 3D',
        subtitle: 'iOS 26 tall stretched clock extending cleanly behind subject',
        badge: 'iOS LONG',
        config: iphoneLong,
      ),
      MasterpieceSuggestion(
        title: 'iPhone Liquid Glass Big',
        subtitle: 'Translucent glowing glass numerals + soft bokeh depth',
        badge: 'iOS GLASS',
        config: iphoneGlass,
      ),
      MasterpieceSuggestion(
        title: 'ગુજરાતી DepthPix Stacked',
        subtitle: 'Bold Gujarati numerals (૦૬ / ૨૧) with crisp outline & 3D depth',
        badge: 'ગુજરાતી',
        config: gujaratiStacked,
      ),
    ];
  }

  static Future<List<MasterpieceSuggestion>> askGeminiVisionStylist({
    required String apiKey,
    required DepthWallpaperConfig baseConfig,
    String userMoodPrompt = '',
  }) async {
    final rawBytes = await File(baseConfig.originalImagePath).readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw Exception('Could not decode photo for AI analysis');
    }
    final thumb = img.copyResize(decoded, width: 480);
    final b64 = base64Encode(img.encodeJpg(thumb, quality: 78));

    final prompt = '''
You are an elite mobile UI & wallpaper Art Director designing lock-screen wallpapers for a Samsung Galaxy S23 Ultra AMOLED display.
Analyze this uploaded photo's subject, colors, lighting, and vertical headroom.
${userMoodPrompt.trim().isNotEmpty ? 'User custom preference: "$userMoodPrompt"' : ''}

Return ONLY a valid JSON object (no markdown fences) with key "styles" containing an array of 4 diverse wallpaper recipes.
Each recipe object MUST use these exact keys and allowed values:
- "title": short creative name (max 28 chars)
- "reason": 1 concise sentence explaining why this fits the photo
- "clockInFront": boolean
- "clockLayout": one of ["depthpixBubbleStacked","iphoneLongStretch","iphoneBigBold","iphoneSmallCompact","iphoneLiquidGlass","classicWide","stackedGiant","magazineOffset","splitFrame","glassCard","neonGlow","hollowOutline","gradientLuxury","verticalSide","swissMinimal"]
- "clockScript": one of ["english","gujarati"]
- "fontFamily": one of ["Fredoka","Titan One","Bangers","Luckiest Guy","Permanent Marker","Inter","Onest","Nunito","Newsreader","Baloo Bhai 2","Shrikhand","Noto Sans Gujarati","Playfair Display","Anton","Bebas Neue","Orbitron"]
- "clockWeight": integer 200 to 900
- "clockStretchY": number 0.9 to 2.2
- "clockOutlineWidth": number 0.0 to 6.0
- "clockRibbonEnabled": boolean
- "dateStyle": one of ["comicItalic","minimalCaps","frostedPill","accentDivider","editorialPair","outlinedTag","hidden"]
- "datePosition": one of ["aboveClock","belowClock","topHeader"]
- "frameStyle": one of ["none","hairlineMuseum","doubleGallery","frostedBezel","neonOledEdge","cornerViewfinder","polaroidCard","cinemaVignette"]
- "backgroundLut": one of ["none","cinematicTealOrange","moodyMatte","goldenHour","cyberNeon","noirHighContrast","vividPop"]
- "backgroundBlur": number 0.0 to 16.0
- "clockPrimaryHex": "#RRGGBB"
- "clockAccentHex": "#RRGGBB"
- "clockOutlineHex": "#RRGGBB"
''';

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent',
    );

    final resp = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey.trim(),
          },
          body: jsonEncode({
            'contents': [
              {
                'parts': [
                  {'text': prompt},
                  {
                    'inline_data': {'mime_type': 'image/jpeg', 'data': b64}
                  }
                ]
              }
            ],
            'generationConfig': {
              'responseMimeType': 'application/json',
              'temperature': 0.7,
            }
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (resp.statusCode != 200) {
      throw Exception('Gemini API HTTP ${resp.statusCode}: ${resp.body}');
    }

    final decodedJson = jsonDecode(resp.body) as Map<String, dynamic>;
    final candidates = decodedJson['candidates'] as List<dynamic>? ?? [];
    if (candidates.isEmpty) throw Exception('Empty AI response');

    final text = candidates.first['content']['parts'][0]['text'] as String;
    final cleanJson =
        text.replaceAll('```json', '').replaceAll('```', '').trim();
    final parsed = jsonDecode(cleanJson) as Map<String, dynamic>;
    final list = parsed['styles'] as List<dynamic>? ?? [];

    return list.map((raw) {
      final m = Map<String, dynamic>.from(raw as Map);
      final pColor = _parseHex(m['clockPrimaryHex']?.toString(), 0xFFFFFFFF);
      final aColor = _parseHex(m['clockAccentHex']?.toString(), 0xFFFFEA00);
      final oColor = _parseHex(m['clockOutlineHex']?.toString(), 0xFF111111);

      final layout = ClockLayoutStyle.values.firstWhere(
        (e) => e.name == m['clockLayout'],
        orElse: () => ClockLayoutStyle.depthpixBubbleStacked,
      );
      final script = ClockScriptMode.values.firstWhere(
        (e) => e.name == m['clockScript'],
        orElse: () => ClockScriptMode.english,
      );
      final dStyle = DateStylePreset.values.firstWhere(
        (e) => e.name == m['dateStyle'],
        orElse: () => DateStylePreset.comicItalic,
      );
      final dPos = DatePosition.values.firstWhere(
        (e) => e.name == m['datePosition'],
        orElse: () => DatePosition.aboveClock,
      );
      final fStyle = FrameStylePreset.values.firstWhere(
        (e) => e.name == m['frameStyle'],
        orElse: () => FrameStylePreset.none,
      );
      final lut = BackgroundLutPreset.values.firstWhere(
        (e) => e.name == m['backgroundLut'],
        orElse: () => BackgroundLutPreset.none,
      );

      final cfg = baseConfig.copyWith(
        clockInFront: m['clockInFront'] as bool? ?? false,
        clockLayout: layout,
        clockScript: script,
        fontFamily: m['fontFamily']?.toString() ?? 'Fredoka',
        clockWeight: ((m['clockWeight'] as num?)?.toInt() ?? 800).clamp(100, 900),
        clockStretchY:
            ((m['clockStretchY'] as num?)?.toDouble() ?? 1.05).clamp(0.8, 2.35),
        clockOutlineWidth:
            ((m['clockOutlineWidth'] as num?)?.toDouble() ?? 3.5).clamp(0.0, 8.0),
        clockRibbonEnabled: m['clockRibbonEnabled'] as bool? ?? false,
        dateStyle: dStyle,
        datePosition: dPos,
        dateColor: dStyle == DateStylePreset.comicItalic ? oColor : aColor,
        frameStyle: fStyle,
        frameColor: aColor,
        backgroundLut: lut,
        backgroundBlurSigma:
            ((m['backgroundBlur'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 24.0),
        clockPrimaryColor: pColor,
        clockAccentColor: aColor,
        clockOutlineColor: oColor,
        subjectRimGlowColor: aColor,
      );

      return MasterpieceSuggestion(
        title: m['title']?.toString() ?? 'Gemini AI Pick',
        subtitle: m['reason']?.toString() ?? 'Custom AI-curated depth style',
        badge: 'GEMINI AI',
        config: cfg,
      );
    }).toList();
  }

  static int _parseHex(String? hex, int fallback) {
    if (hex == null) return fallback;
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) return int.tryParse('FF$clean', radix: 16) ?? fallback;
    if (clean.length == 8) return int.tryParse(clean, radix: 16) ?? fallback;
    return fallback;
  }
}
