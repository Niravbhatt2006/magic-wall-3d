import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'native_depth_bridge.dart';

class BuiltInWallpaperItem {
  final String id;
  final String title;
  final String category;
  final bool isOfflineProcedural;
  final String? imageUrl;
  final List<Color> previewColors;

  const BuiltInWallpaperItem({
    required this.id,
    required this.title,
    required this.category,
    this.isOfflineProcedural = false,
    this.imageUrl,
    required this.previewColors,
  });
}

class WallpaperGalleryService {
  static const List<String> categories = [
    'All',
    'Offline 3D Studio',
    'Nature',
    'Cars & Bikes',
    'Architecture',
    'Space & Neon',
    'Minimal',
  ];

  static const List<BuiltInWallpaperItem> catalog = [
    // 8 Instant 100%-Offline Procedural 3D Wallpapers (work anywhere, zero internet)
    BuiltInWallpaperItem(
      id: 'proc_aurora_peak',
      title: 'Aurora Alpine Peak',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF061624), Color(0xFF00E5A0), Color(0xFF0B253A)],
    ),
    BuiltInWallpaperItem(
      id: 'proc_obsidian_gold',
      title: 'Obsidian & Liquid Gold',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF09090C), Color(0xFFD4AF37), Color(0xFF2B2111)],
    ),
    BuiltInWallpaperItem(
      id: 'proc_cyber_monolith',
      title: 'Cyberpunk Neon Monolith',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF0E0526), Color(0xFFFF2E93), Color(0xFF00F0FF)],
    ),
    BuiltInWallpaperItem(
      id: 'proc_sunset_dunes',
      title: 'Sahara Sunset Dunes',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF2E1226), Color(0xFFFF7A3D), Color(0xFFFFD07B)],
    ),
    BuiltInWallpaperItem(
      id: 'proc_emerald_prism',
      title: 'Emerald Crystal Prism',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF031915), Color(0xFF00C896), Color(0xFF7BFFE0)],
    ),
    BuiltInWallpaperItem(
      id: 'proc_solar_eclipse',
      title: 'Deep Space Eclipse',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF04040A), Color(0xFFFF6D00), Color(0xFF1A1033)],
    ),
    BuiltInWallpaperItem(
      id: 'proc_bauhaus_arch',
      title: 'Minimal Bauhaus Arch',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF1C2029), Color(0xFFE07A5F), Color(0xFFF2CC8F)],
    ),
    BuiltInWallpaperItem(
      id: 'proc_sakura_moon',
      title: 'Sakura Twilight Moon',
      category: 'Offline 3D Studio',
      isOfflineProcedural: true,
      previewColors: [Color(0xFF19132E), Color(0xFFFF8FAB), Color(0xFFFFCCD5)],
    ),

    // 16 Curated High-Resolution Online Photography Wallpapers (cached locally on tap)
    BuiltInWallpaperItem(
      id: 'web_mountain_snow',
      title: 'Alpine Dawn Ridge',
      category: 'Nature',
      imageUrl:
          'https://images.unsplash.com/photo-1519681393784-d120267933ba?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF0F2027), Color(0xFF2C5364)],
    ),
    BuiltInWallpaperItem(
      id: 'web_fuji_dusk',
      title: 'Volcanic Twilight Peak',
      category: 'Nature',
      imageUrl:
          'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF1F2A44), Color(0xFF5D7396)],
    ),
    BuiltInWallpaperItem(
      id: 'web_forest_mist',
      title: 'Emerald Mist Pines',
      category: 'Nature',
      imageUrl:
          'https://images.unsplash.com/photo-1448375240586-882707db888b?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF0D261C), Color(0xFF2E5945)],
    ),
    BuiltInWallpaperItem(
      id: 'web_ocean_cliff',
      title: 'Dramatic Sea Stack',
      category: 'Nature',
      imageUrl:
          'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF14425B), Color(0xFFE6A57E)],
    ),
    BuiltInWallpaperItem(
      id: 'web_supercar_dark',
      title: 'Stealth Supercar',
      category: 'Cars & Bikes',
      imageUrl:
          'https://images.unsplash.com/photo-1544636331-e26879cd4d9b?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF121212), Color(0xFFB71C1C)],
    ),
    BuiltInWallpaperItem(
      id: 'web_sportbike_night',
      title: 'Night Rider Superbike',
      category: 'Cars & Bikes',
      imageUrl:
          'https://images.unsplash.com/photo-1558981403-c5f9899a28bc?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF1A1C22), Color(0xFFFF6D00)],
    ),
    BuiltInWallpaperItem(
      id: 'web_porsche_studio',
      title: 'Track GT Silhouette',
      category: 'Cars & Bikes',
      imageUrl:
          'https://images.unsplash.com/photo-1503376780353-7e6692767b70?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF1D222B), Color(0xFF607D8B)],
    ),
    BuiltInWallpaperItem(
      id: 'web_tower_sky',
      title: 'Skyscraper Glass Spire',
      category: 'Architecture',
      imageUrl:
          'https://images.unsplash.com/photo-1486406146926-c627a92ad1ab?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF102A43), Color(0xFF486581)],
    ),
    BuiltInWallpaperItem(
      id: 'web_bridge_fog',
      title: 'Golden Suspension Tower',
      category: 'Architecture',
      imageUrl:
          'https://images.unsplash.com/photo-1501594907352-04cda38ebc29?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF3E1F1B), Color(0xFFD96B43)],
    ),
    BuiltInWallpaperItem(
      id: 'web_tokyo_neon',
      title: 'Tokyo Cyber Alley',
      category: 'Space & Neon',
      imageUrl:
          'https://images.unsplash.com/photo-1503899036084-c55cdd92da26?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF1A0933), Color(0xFFFF2E93)],
    ),
    BuiltInWallpaperItem(
      id: 'web_nebula_space',
      title: 'Deep Cosmos Nebula',
      category: 'Space & Neon',
      imageUrl:
          'https://images.unsplash.com/photo-1462331940025-496dfbfc7564?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF0A061C), Color(0xFF7B2CBF)],
    ),
    BuiltInWallpaperItem(
      id: 'web_astronaut_glow',
      title: 'Lunar Orbit Explorer',
      category: 'Space & Neon',
      imageUrl:
          'https://images.unsplash.com/photo-1446776811953-b23d57bd21aa?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF050A14), Color(0xFF1E88E5)],
    ),
    BuiltInWallpaperItem(
      id: 'web_minimal_dune',
      title: 'Sculpted Sand Curve',
      category: 'Minimal',
      imageUrl:
          'https://images.unsplash.com/photo-1509316975850-ff9c5deb0cd9?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF3D291E), Color(0xFFD4A373)],
    ),
    BuiltInWallpaperItem(
      id: 'web_minimal_abstract',
      title: 'Fluid 3D Ribbon',
      category: 'Minimal',
      imageUrl:
          'https://images.unsplash.com/photo-1557672172-298e090bd0f1?auto=format&fit=crop&w=1080&q=85',
      previewColors: [Color(0xFF2D142C), Color(0xFFEE4540)],
    ),
  ];

  /// Downloads or generates the selected built-in wallpaper and returns a local file path.
  static Future<String> resolveWallpaperFile(BuiltInWallpaperItem item) async {
    final cacheDir = await NativeDepthBridge.getAppCacheDir();
    final dir = Directory('$cacheDir/gallery_wallpapers');
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final targetFile = File('${dir.path}/${item.id}.jpg');
    if (targetFile.existsSync() && targetFile.lengthSync() > 10240) {
      return targetFile.path;
    }

    if (item.isOfflineProcedural) {
      return _generateProceduralWallpaper(item, targetFile.path);
    }

    if (item.imageUrl != null) {
      final resp = await http
          .get(Uri.parse(item.imageUrl!))
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode == 200 && resp.bodyBytes.length > 5000) {
        await targetFile.writeAsBytes(resp.bodyBytes);
        return targetFile.path;
      }
      throw Exception('Download failed (HTTP ${resp.statusCode})');
    }

    throw Exception('Wallpaper source missing');
  }

  /// Generates crisp 900x1950 high-contrast 3D studio art completely offline!
  static Future<String> _generateProceduralWallpaper(
      BuiltInWallpaperItem item, String outPath) async {
    const w = 900;
    const h = 1950;
    final canvas = img.Image(width: w, height: h);
    final c0 = item.previewColors[0];
    final c1 = item.previewColors.length > 1 ? item.previewColors[1] : c0;
    final c2 = item.previewColors.length > 2 ? item.previewColors[2] : c1;

    final seed = item.id.hashCode.abs() % 97;

    for (int y = 0; y < h; y++) {
      final ny = y / h;
      for (int x = 0; x < w; x++) {
        final nx = x / w;

        // Smooth atmospheric gradient sky
        final tSky = (ny * 1.15).clamp(0.0, 1.0);
        double r = _lerp(c0.r * 255, c2.r * 255, tSky * 0.55);
        double g = _lerp(c0.g * 255, c2.g * 255, tSky * 0.55);
        double b = _lerp(c0.b * 255, c2.b * 255, tSky * 0.55);

        // Glowing celestial / studio light halo behind the subject
        final dx = nx - 0.5;
        final dy = ny - 0.44;
        final dist = math.sqrt(dx * dx + dy * dy * 2.2);
        final halo = math.exp(-dist * 4.5);
        r += c1.r * 255 * halo * 0.85;
        g += c1.g * 255 * halo * 0.85;
        b += c1.b * 255 * halo * 0.85;

        // Crisp sculptural 3D foreground silhouette (great for ML Kit depth!)
        bool isHero = false;
        double shade = 0.0;

        if (item.id == 'proc_solar_eclipse' || item.id == 'proc_sakura_moon') {
          final orbDist = math.sqrt(dx * dx + (ny - 0.54) * (ny - 0.54) * 3.8);
          if (orbDist < 0.27) {
            isHero = true;
            shade = (1.0 - orbDist / 0.27);
          }
        } else if (item.id == 'proc_cyber_monolith' ||
            item.id == 'proc_bauhaus_arch') {
          if (nx > 0.26 && nx < 0.74 && ny > 0.38) {
            isHero = true;
            shade = 0.35 + (1.0 - (nx - 0.26) / 0.48) * 0.65;
          }
        } else {
          // Layered sculpted mountain peak / crystal monolith
          final peakHeight = 0.36 +
              (nx - 0.5).abs() * 0.72 +
              math.sin(nx * 14.0 + seed) * 0.035;
          if (ny > peakHeight) {
            isHero = true;
            shade = ((ny - peakHeight) * 2.4).clamp(0.15, 1.0);
          }
        }

        if (isHero) {
          final rim = (1.0 - shade).clamp(0.0, 1.0);
          r = _lerp(c0.r * 90, c1.r * 255, rim * 0.75 + 0.12);
          g = _lerp(c0.g * 90, c1.g * 255, rim * 0.75 + 0.12);
          b = _lerp(c0.b * 90, c1.b * 255, rim * 0.75 + 0.12);
        }

        canvas.setPixelRgb(
          x,
          y,
          r.clamp(0, 255).toInt(),
          g.clamp(0, 255).toInt(),
          b.clamp(0, 255).toInt(),
        );
      }
    }

    final jpg = img.encodeJpg(canvas, quality: 92);
    await File(outPath).writeAsBytes(jpg);
    return outPath;
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}
