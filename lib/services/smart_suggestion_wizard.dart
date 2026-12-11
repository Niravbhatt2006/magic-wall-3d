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

  /// Generates 5 genuinely diverse AI Masterpiece presets, automatically detecting
  /// whether the subject sits too high in portrait mode and offering Clock-In-Front,
  /// Split-Frame, and Scaled-Subject solutions!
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
    final p3 = palettes.length > 3 ? palettes[3] : p0;

    // Detect if the subject climbs high into the clock zone (portrait overlap!)
    final highSubject = subjectBounds.top < 0.24;
    final idealClockY =
        highSubject ? 0.08 : (subjectBounds.top - 0.10).clamp(0.08, 0.26);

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
      clockOffsetY: idealClockY,
      clockPrimaryColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
      dateColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
      frameColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      subjectRimGlowColor: (p0)?.rimGlow.toARGB32() ?? 0xFFFFFFFF,
    );

    // 1. Smart Portrait / Hero Signature (Auto-shifts subject slightly down if too high!)
    final heroConfig = base.copyWith(
      clockInFront: false,
      clockLayout: ClockLayoutStyle.classicWide,
      fontFamily: archetype == 'Motorsport & Machine'
          ? 'Syne'
          : (archetype == 'Architecture & Urban'
              ? 'Space Grotesk'
              : 'Playfair Display'),
      clockScale: 1.04,
      subjectScale: highSubject ? 0.90 : 1.0,
      subjectOffsetY: highSubject ? 0.12 : 0.0,
      dateStyle: DateStylePreset.accentDivider,
      backgroundLut: archetype == 'Portrait & Editorial'
          ? BackgroundLutPreset.goldenHour
          : BackgroundLutPreset.cinematicTealOrange,
      backgroundBlurSigma: 4.5,
      frameStyle: FrameStylePreset.none,
    );

    // 2. Clear-View Front Clock (Never hidden by tall portraits or objects!)
    final frontClockConfig = base.copyWith(
      clockInFront: true,
      clockLayout: ClockLayoutStyle.glassCard,
      fontFamily: 'Outfit',
      clockScale: 1.0,
      clockOffsetY: 0.12,
      clockGlassBlur: 14.0,
      clockPrimaryColor: (p2 ?? p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFE8D5B7,
      dateStyle: DateStylePreset.frostedPill,
      datePosition: DatePosition.aboveClock,
      backgroundLut: BackgroundLutPreset.moodyMatte,
      backgroundBlurSigma: 6.0,
      frameStyle: FrameStylePreset.hairlineMuseum,
      parallaxStrength: 0.80,
    );

    // 3. Stacked Giant Magazine Poster
    final stackedConfig = base.copyWith(
      clockInFront: highSubject,
      clockLayout: ClockLayoutStyle.stackedGiant,
      fontFamily: 'Anton',
      clockScale: 1.15,
      clockOffsetY: 0.12,
      clockStretchY: 1.10,
      clockPrimaryColor: (p1 ?? p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p0)?.clockAccent.toARGB32() ?? 0xFFFFD54F,
      dateStyle: DateStylePreset.editorialPair,
      datePosition: DatePosition.topHeader,
      backgroundLut: BackgroundLutPreset.vividPop,
      backgroundBlurSigma: 5.0,
      frameStyle: FrameStylePreset.doubleGallery,
    );

    // 4. Split Frame (Hours left, Minutes right — frames central portraits!)
    final splitConfig = base.copyWith(
      clockInFront: false,
      clockLayout: ClockLayoutStyle.splitFrame,
      fontFamily: 'Bebas Neue',
      clockScale: 1.25,
      clockOffsetY: 0.22,
      clockPrimaryColor: (p0)?.clockPrimary.toARGB32() ?? 0xFFFFFFFF,
      clockAccentColor: (p3 ?? p1 ?? p0)?.clockAccent.toARGB32() ?? 0xFF64FFDA,
      dateStyle: DateStylePreset.outlinedTag,
      datePosition: DatePosition.topHeader,
      backgroundLut: BackgroundLutPreset.noirHighContrast,
      backgroundBlurSigma: 7.0,
      frameStyle: FrameStylePreset.cornerViewfinder,
    );

    // 5. OLED Neon Hollow Outline + Glowing Edge Frame
    final neonConfig = base.copyWith(
      clockInFront: true,
      clockLayout: ClockLayoutStyle.neonGlow,
      fontFamily: 'Orbitron',
      clockScale: 0.94,
      clockOffsetY: 0.13,
      clockOutlineWidth: 2.2,
      clockPrimaryColor: (p3 ?? p1 ?? p0)?.clockPrimary.toARGB32() ?? 0xFF00E5FF,
      clockAccentColor: (p3 ?? p0)?.rimGlow.toARGB32() ?? 0xFFFF4081,
      dateStyle: DateStylePreset.frostedPill,
      datePosition: DatePosition.belowClock,
      backgroundLut: BackgroundLutPreset.cyberNeon,
      backgroundBlurSigma: 3.5,
      frameStyle: FrameStylePreset.neonOledEdge,
      frameColor: (p3 ?? p0)?.rimGlow.toARGB32() ?? 0xFF00E5FF,
      relightingIntensity: 0.85,
      atmosphericFogIntensity: 0.50,
    );

    return [
      MasterpieceSuggestion(
        title: '$archetype 3D Depth',
        subtitle: highSubject
            ? 'Auto-scaled subject down so digits stay clear behind subject'
            : 'Balanced 3D depth occlusion, HCT contrast lock & bokeh',
        badge: 'AI TOP PICK',
        config: heroConfig,
      ),
      MasterpieceSuggestion(
        title: 'Crystal Front Glass (Zero Overlap)',
        subtitle: 'Clock brought IN FRONT with frosted glass + museum frame',
        badge: 'CLOCK FRONT',
        config: frontClockConfig,
      ),
      MasterpieceSuggestion(
        title: 'Stacked Giant Editorial',
        subtitle: 'Bold 2-line magazine digits + double gallery border',
        badge: 'MAGAZINE',
        config: stackedConfig,
      ),
      MasterpieceSuggestion(
        title: 'Split-Frame Portrait Cinema',
        subtitle: 'Hours left, minutes right framing your subject + viewfinder',
        badge: 'SPLIT 3D',
        config: splitConfig,
      ),
      MasterpieceSuggestion(
        title: 'OLED Neon Edge & Relight',
        subtitle: 'Glowing neon digits, AMOLED edge frame & volumetric mist',
        badge: 'AMOLED HDR',
        config: neonConfig,
      ),
    ];
  }

  /// Optional Real Gemini Vision AI Art Director (gemini-3.5-flash-lite).
  /// Analyzes the user's photo and returns 4 bespoke wallpaper designs in JSON!
  static Future<List<MasterpieceSuggestion>> askGeminiVisionStylist({
    required String apiKey,
    required DepthWallpaperConfig baseConfig,
    String userMoodPrompt = '',
  }) async {
    // Compress image to small 512px JPEG thumbnail for instant <2s response & tiny bandwidth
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
Each recipe object MUST use these exact keys and allowed enum values:
- "title": short creative name (max 28 chars)
- "reason": 1 concise sentence explaining why this fits the photo
- "clockInFront": boolean (set true if subject reaches the top 25% of photo and would block the clock!)
- "clockLayout": one of ["classicWide","stackedGiant","magazineOffset","splitFrame","glassCard","neonGlow","hollowOutline","gradientLuxury","verticalSide","swissMinimal"]
- "fontFamily": one of ["Playfair Display","Outfit","Anton","Syne","Space Grotesk","Cinzel","Bebas Neue","Oswald","Bodoni Moda","Orbitron","Montserrat","Abril Fatface"]
- "dateStyle": one of ["minimalCaps","frostedPill","accentDivider","editorialPair","outlinedTag","hidden"]
- "datePosition": one of ["aboveClock","belowClock","topHeader"]
- "frameStyle": one of ["none","hairlineMuseum","doubleGallery","frostedBezel","neonOledEdge","cornerViewfinder","polaroidCard","cinemaVignette"]
- "backgroundLut": one of ["none","cinematicTealOrange","moodyMatte","goldenHour","cyberNeon","noirHighContrast","vividPop"]
- "backgroundBlur": number 0.0 to 18.0
- "subjectScale": number 0.75 to 1.25
- "subjectOffsetY": number -0.10 to 0.22
- "clockOffsetY": number 0.08 to 0.30
- "clockPrimaryHex": "#RRGGBB" high contrast against background
- "clockAccentHex": "#RRGGBB" harmonious accent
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
                    'inline_data': {
                      'mime_type': 'image/jpeg',
                      'data': b64,
                    }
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
      final aColor = _parseHex(m['clockAccentHex']?.toString(), 0xFFE8D5B7);

      final layout = ClockLayoutStyle.values.firstWhere(
        (e) => e.name == m['clockLayout'],
        orElse: () => ClockLayoutStyle.classicWide,
      );
      final dStyle = DateStylePreset.values.firstWhere(
        (e) => e.name == m['dateStyle'],
        orElse: () => DateStylePreset.minimalCaps,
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
        fontFamily: m['fontFamily']?.toString() ?? 'Playfair Display',
        dateStyle: dStyle,
        datePosition: dPos,
        dateColor: aColor,
        frameStyle: fStyle,
        frameColor: aColor,
        backgroundLut: lut,
        backgroundBlurSigma:
            ((m['backgroundBlur'] as num?)?.toDouble() ?? 4.0).clamp(0.0, 24.0),
        subjectScale:
            ((m['subjectScale'] as num?)?.toDouble() ?? 1.0).clamp(0.6, 1.5),
        subjectOffsetY:
            ((m['subjectOffsetY'] as num?)?.toDouble() ?? 0.0).clamp(-0.2, 0.3),
        clockOffsetY:
            ((m['clockOffsetY'] as num?)?.toDouble() ?? 0.14).clamp(0.06, 0.45),
        clockPrimaryColor: pColor,
        clockAccentColor: aColor,
        subjectRimGlowColor: aColor,
        clockGlassBlur: layout == ClockLayoutStyle.glassCard ? 14.0 : 0.0,
        clockOutlineWidth: (layout == ClockLayoutStyle.hollowOutline ||
                layout == ClockLayoutStyle.neonGlow)
            ? 2.2
            : 0.0,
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
    if (clean.length == 6) {
      return int.tryParse('FF$clean', radix: 16) ?? fallback;
    }
    if (clean.length == 8) {
      return int.tryParse(clean, radix: 16) ?? fallback;
    }
    return fallback;
  }
}
