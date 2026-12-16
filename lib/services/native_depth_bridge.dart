import 'package:flutter/services.dart';
import '../models/depth_wallpaper_config.dart';

class NeuralDepthResult {
  final String normalizedImagePath;
  final String foregroundCutoutPath;
  final String depthMapPath;
  final String depthEngineUsed;
  final int imageWidth;
  final int imageHeight;
  final SubjectBounds subjectBounds;
  final List<String> labels;
  final bool hasForegroundSubject;
  final int removedTextBlocks;

  const NeuralDepthResult({
    required this.normalizedImagePath,
    required this.foregroundCutoutPath,
    required this.depthMapPath,
    required this.depthEngineUsed,
    required this.imageWidth,
    required this.imageHeight,
    required this.subjectBounds,
    required this.labels,
    required this.hasForegroundSubject,
    this.removedTextBlocks = 0,
  });
}

class NativeDepthBridge {
  static const MethodChannel _channel =
      MethodChannel('com.magicwall3d.app/depth_engine');

  static Future<NeuralDepthResult> analyzeAndBuildDepthMap(
    String imagePath, {
    bool removeBackgroundText = false,
    bool cleanTopBackdrop = false,
  }) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'analyzeAndBuildDepthMap',
      {
        'imagePath': imagePath,
        'removeBackgroundText': removeBackgroundText,
        'cleanTopBackdrop': cleanTopBackdrop,
      },
    );

    if (result == null) {
      throw PlatformException(
        code: 'DEPTH_NULL',
        message: 'Native depth engine returned null.',
      );
    }

    final boundsMap = Map<String, dynamic>.from(result['bounds'] as Map);
    final rawLabels = (result['labels'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();

    return NeuralDepthResult(
      normalizedImagePath:
          result['normalizedImagePath'] as String? ?? imagePath,
      foregroundCutoutPath: result['cutoutPath'] as String,
      depthMapPath: result['depthMapPath'] as String,
      depthEngineUsed:
          result['depthEngineUsed'] as String? ?? 'MLKit-ContinuousDepth',
      imageWidth: (result['imageWidth'] as num?)?.toInt() ?? 1080,
      imageHeight: (result['imageHeight'] as num?)?.toInt() ?? 2222,
      subjectBounds: SubjectBounds.fromJson(boundsMap),
      labels: rawLabels,
      hasForegroundSubject: result['hasSubject'] as bool? ?? true,
      removedTextBlocks: (result['removedTextBlocks'] as num?)?.toInt() ?? 0,
    );
  }

  static Future<bool> applyLiveWallpaper(DepthWallpaperConfig config) async {
    final ok = await _channel.invokeMethod<bool>(
      'applyLiveWallpaper',
      {'configJson': config.toJsonString()},
    );
    return ok ?? false;
  }

  static Future<void> syncLiveWallpaperConfig(
      DepthWallpaperConfig config) async {
    await _channel.invokeMethod<void>(
      'syncLiveWallpaperConfig',
      {'configJson': config.toJsonString()},
    );
  }

  static Future<Map<String, String>> exportHdrAndLockStarBundle(
      DepthWallpaperConfig config) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'exportHdrAndLockStarBundle',
      {'configJson': config.toJsonString()},
    );
    return {
      'wallpaperUri': result?['wallpaperUri']?.toString() ?? '',
      'cutoutUri': result?['cutoutUri']?.toString() ?? '',
      'hdrMode': result?['hdrMode']?.toString() ?? 'SDR',
    };
  }

  static Future<double> getAmbientLuxNormalized() async {
    try {
      final val = await _channel.invokeMethod<double>('getAmbientLux');
      return (val ?? 0.5).clamp(0.0, 1.0);
    } catch (_) {
      return 0.5;
    }
  }

  static Future<String> getAppCacheDir() async {
    final p = await _channel.invokeMethod<String>('getAppCacheDir');
    return p ?? '/data/local/tmp';
  }

  static Future<void> saveGeminiApiKey(String key) async {
    await _channel.invokeMethod<void>('saveGeminiApiKey', {'apiKey': key});
  }

  static Future<String> loadGeminiApiKey() async {
    final k = await _channel.invokeMethod<String>('loadGeminiApiKey');
    return k ?? '';
  }
}
