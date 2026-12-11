import 'package:flutter/services.dart';
import '../models/depth_wallpaper_config.dart';

class NeuralDepthResult {
  final String foregroundCutoutPath;
  final String depthMapPath;
  final String depthEngineUsed;
  final SubjectBounds subjectBounds;
  final List<String> labels;
  final bool hasForegroundSubject;

  const NeuralDepthResult({
    required this.foregroundCutoutPath,
    required this.depthMapPath,
    required this.depthEngineUsed,
    required this.subjectBounds,
    required this.labels,
    required this.hasForegroundSubject,
  });
}

class NativeDepthBridge {
  static const MethodChannel _channel =
      MethodChannel('com.magicwall3d.app/depth_engine');

  static Future<NeuralDepthResult> analyzeAndBuildDepthMap(
      String imagePath) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'analyzeAndBuildDepthMap',
      {'imagePath': imagePath},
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
      foregroundCutoutPath: result['cutoutPath'] as String,
      depthMapPath: result['depthMapPath'] as String,
      depthEngineUsed:
          result['depthEngineUsed'] as String? ?? 'MLKit-ContinuousDepth',
      subjectBounds: SubjectBounds.fromJson(boundsMap),
      labels: rawLabels,
      hasForegroundSubject: result['hasSubject'] as bool? ?? true,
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
}
