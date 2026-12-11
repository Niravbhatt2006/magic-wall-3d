import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/depth_wallpaper_config.dart';
import '../services/color_harmony_engine.dart';
import '../services/native_depth_bridge.dart';
import '../services/smart_suggestion_wizard.dart';
import '../widgets/depth_canvas_preview.dart';

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final ImagePicker _picker = ImagePicker();

  DepthWallpaperConfig? _config;
  List<HarmonyPalette> _palettes = [];
  List<MasterpieceSuggestion> _suggestions = [];
  bool _isProcessing = false;
  String _statusMessage = '';
  int _selectedTab = 0;

  static const _curatedFonts = [
    ('Playfair Display', ClockStylePreset.editorialSerif, 'Editorial Serif'),
    ('Outfit', ClockStylePreset.frostedGlass, 'Refractive Glass'),
    ('Anton', ClockStylePreset.adaptiveStretch, 'Adaptive Stretch'),
    ('Space Grotesk', ClockStylePreset.minimalGeometric, 'Minimal Modern'),
    ('Syne', ClockStylePreset.brutalistOutline, 'Bold Outline'),
    ('Cinzel', ClockStylePreset.editorialSerif, 'Luxury Roman'),
  ];

  Future<void> _pickAndProcessImage() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 98,
    );
    if (picked == null) return;

    setState(() {
      _isProcessing = true;
      _statusMessage =
          'Running on-device Neural 2.5D Depth & Subject Segmentation...';
    });

    try {
      final seg = await NativeDepthBridge.analyzeAndBuildDepthMap(picked.path);

      setState(() {
        _statusMessage =
            'Computing Material HCT Color Harmony & WCAG Contrast Lock...';
      });
      final palettes = await ColorHarmonyEngine.analyzeImage(picked.path);

      final suggestions = SmartSuggestionWizard.generateSuggestions(
        originalImagePath: picked.path,
        foregroundCutoutPath: seg.foregroundCutoutPath,
        depthMapPath: seg.depthMapPath,
        depthEngineUsed: seg.depthEngineUsed,
        subjectBounds: seg.subjectBounds,
        labels: seg.labels,
        palettes: palettes,
      );

      setState(() {
        _palettes = palettes;
        _suggestions = suggestions;
        _config = suggestions.first.config;
        _isProcessing = false;
        _selectedTab = 0;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Engine: ${seg.depthEngineUsed} • Detected "${suggestions.first.config.detectedArchetype}"',
            ),
          ),
        );
      }
    } catch (e) {
      setState(() => _isProcessing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not process photo: $e')),
        );
      }
    }
  }

  Future<void> _importCustomFont() async {
    if (_config == null) return;
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['ttf', 'otf'],
    );
    final path = res?.files.single.path;
    if (path == null) return;

    final loader = FontLoader('CustomUserFont');
    final bytes = await File(path).readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();

    _updateConfig(_config!.copyWith(
      clockPreset: ClockStylePreset.customTtf,
      customFontPath: path,
      fontFamily: 'CustomUserFont',
    ));
  }

  void _updateConfig(DepthWallpaperConfig next) {
    setState(() => _config = next);
    NativeDepthBridge.syncLiveWallpaperConfig(next);
  }

  Future<void> _applyLiveWallpaper() async {
    if (_config == null) return;
    final ok = await NativeDepthBridge.applyLiveWallpaper(_config!);
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'One UI 9.0 Tip: Set on Lock & Home Screen. Tap anywhere on wallpaper to test S-Pen/touch ripples!',
          ),
          duration: Duration(seconds: 5),
        ),
      );
    }
  }

  Future<void> _exportHdrAndLockStar() async {
    if (_config == null) return;
    final out = await NativeDepthBridge.exportHdrAndLockStarBundle(_config!);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Exported ${out['hdrMode']} wallpaper + PNG cutout to Pictures/MagicWall3D!',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Magic Wall 3D v2',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (_config != null)
            IconButton(
              tooltip: 'Upload new photo',
              icon: const Icon(Icons.add_photo_alternate_outlined),
              onPressed: _pickAndProcessImage,
            ),
        ],
      ),
      body: SafeArea(
        child: _isProcessing
            ? _buildLoadingView()
            : _config == null
                ? _buildEmptyUploadHero(cs)
                : _buildStudioWorkspace(cs),
      ),
    );
  }

  Widget _buildLoadingView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            Text(
              _statusMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyUploadHero(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 98,
              height: 98,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [cs.primary, cs.tertiary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(Icons.auto_awesome_motion_rounded,
                  size: 48, color: Colors.white),
            ),
            const SizedBox(height: 24),
            const Text(
              'Beyond 3D Depth Wallpapers',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              'Continuous 2.5D GPU Parallax, real-time 3D normal relighting, ambient lux adaptation, Ultra HDR gain-map export, and tactile touch ripples — engineered for Galaxy S23 Ultra & iOS.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, color: cs.onSurfaceVariant, height: 1.45),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _pickAndProcessImage,
              icon: const Icon(Icons.upload_rounded),
              label: const Text('Choose Photo & Launch AI Studio'),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStudioWorkspace(ColorScheme cs) {
    final cfg = _config!;
    return Column(
      children: [
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 6),
            child: AspectRatio(
              aspectRatio: 9 / 19.5,
              child: DepthCanvasPreview(
                config: cfg,
                onClockDragDelta: (delta) {
                  _updateConfig(cfg.copyWith(
                    clockOffsetX:
                        (cfg.clockOffsetX + delta.dx).clamp(-0.35, 0.35),
                    clockOffsetY:
                        (cfg.clockOffsetY + delta.dy).clamp(0.05, 0.60),
                  ));
                },
              ),
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 6),
                NavigationBar(
                  height: 60,
                  selectedIndex: _selectedTab,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedTab = i),
                  destinations: const [
                    NavigationDestination(
                        icon: Icon(Icons.auto_awesome), label: 'AI Wizard'),
                    NavigationDestination(
                        icon: Icon(Icons.text_fields), label: 'Clock'),
                    NavigationDestination(
                        icon: Icon(Icons.palette_outlined), label: 'Color'),
                    NavigationDestination(
                        icon: Icon(Icons.view_in_ar), label: '2.5D & Apply'),
                  ],
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: _buildActiveTab(cfg, cs),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveTab(DepthWallpaperConfig cfg, ColorScheme cs) {
    switch (_selectedTab) {
      case 0:
        return _buildWizardTab(cs);
      case 1:
        return _buildTypographyTab(cfg);
      case 2:
        return _buildColorAndGradingTab(cfg);
      case 3:
      default:
        return _buildNextGen3DApplyTab(cfg);
    }
  }

  Widget _buildWizardTab(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Smart Subject Suggestions (Tap Preview for Ripple)',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        const SizedBox(height: 8),
        ..._suggestions.map(
          (s) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              title: Row(
                children: [
                  Expanded(
                    child: Text(s.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      s.badge,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              subtitle: Text(s.subtitle),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14),
              onTap: () => _updateConfig(s.config),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTypographyTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ..._curatedFonts.map(
              (f) => ChoiceChip(
                label: Text(f.$3),
                selected: cfg.fontFamily == f.$1,
                onSelected: (_) => _updateConfig(cfg.copyWith(
                  fontFamily: f.$1,
                  clockPreset: f.$2,
                  clearCustomFont: true,
                  clockGlassBlur:
                      f.$2 == ClockStylePreset.frostedGlass ? 14.0 : 0.0,
                  clockOutlineWidth:
                      f.$2 == ClockStylePreset.brutalistOutline ? 2.2 : 0.0,
                )),
              ),
            ),
            ActionChip(
              avatar: const Icon(Icons.font_download_outlined, size: 16),
              label: const Text('Import .TTF/.OTF'),
              onPressed: _importCustomFont,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sliderRow(
          'Clock Scale',
          cfg.clockScale,
          0.65,
          1.45,
          (v) => _updateConfig(cfg.copyWith(clockScale: v)),
        ),
        _sliderRow(
          'Adaptive Stretch',
          cfg.clockStretchY,
          0.85,
          1.60,
          (v) => _updateConfig(cfg.copyWith(clockStretchY: v)),
        ),
        _sliderRow(
          'Glass Refraction',
          cfg.clockGlassBlur,
          0.0,
          20.0,
          (v) => _updateConfig(cfg.copyWith(
            clockGlassBlur: v,
            clockPreset:
                v > 0 ? ClockStylePreset.frostedGlass : cfg.clockPreset,
          )),
        ),
        _sliderRow(
          'Outline Stroke',
          cfg.clockOutlineWidth,
          0.0,
          4.0,
          (v) => _updateConfig(cfg.copyWith(clockOutlineWidth: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('24-Hour Clock Format'),
          value: cfg.is24HourFormat,
          onChanged: (v) => _updateConfig(cfg.copyWith(is24HourFormat: v)),
        ),
      ],
    );
  }

  Widget _buildColorAndGradingTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Material HCT Auto-Harmony (WCAG Contrast Locked)',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 62,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _palettes.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final p = _palettes[i];
              return GestureDetector(
                onTap: () => _updateConfig(cfg.copyWith(
                  clockPrimaryColor: p.clockPrimary.toARGB32(),
                  clockAccentColor: p.clockAccent.toARGB32(),
                  subjectRimGlowColor: p.rimGlow.toARGB32(),
                )),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: cfg.clockPrimaryColor == p.clockPrimary.toARGB32()
                          ? Theme.of(context).colorScheme.primary
                          : Colors.white24,
                      width: 2,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(radius: 12, backgroundColor: p.clockPrimary),
                      const SizedBox(width: 6),
                      CircleAvatar(radius: 9, backgroundColor: p.clockAccent),
                      const SizedBox(width: 8),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700)),
                          Text(
                            'Contrast ${p.contrastRatio.toStringAsFixed(1)}:1',
                            style: const TextStyle(
                                fontSize: 10, color: Colors.white70),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Split Background LUT (Subject Stays True)',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: BackgroundLutPreset.values
              .map(
                (lut) => ChoiceChip(
                  label: Text(lut.name),
                  selected: cfg.backgroundLut == lut,
                  onSelected: (_) =>
                      _updateConfig(cfg.copyWith(backgroundLut: lut)),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 10),
        _sliderRow(
          'Background Bokeh',
          cfg.backgroundBlurSigma,
          0.0,
          20.0,
          (v) => _updateConfig(cfg.copyWith(backgroundBlurSigma: v)),
        ),
        _sliderRow(
          'Subject Vibrance',
          cfg.subjectVibrance,
          0.6,
          1.5,
          (v) => _updateConfig(cfg.copyWith(subjectVibrance: v)),
        ),
        _sliderRow(
          'Subject Rim Glow',
          cfg.subjectRimGlowIntensity,
          0.0,
          1.0,
          (v) => _updateConfig(cfg.copyWith(subjectRimGlowIntensity: v)),
        ),
      ],
    );
  }

  Widget _buildNextGen3DApplyTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sliderRow(
          '2.5D POM Depth',
          cfg.parallaxStrength,
          0.0,
          1.0,
          (v) => _updateConfig(cfg.copyWith(parallaxStrength: v)),
        ),
        _sliderRow(
          '3D Normal Relight',
          cfg.relightingIntensity,
          0.0,
          1.0,
          (v) => _updateConfig(cfg.copyWith(relightingIntensity: v)),
        ),
        _sliderRow(
          'Depth Mist / Fog',
          cfg.atmosphericFogIntensity,
          0.0,
          1.0,
          (v) => _updateConfig(cfg.copyWith(atmosphericFogIntensity: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('3D Subject Occlusion'),
          value: cfg.enableDepthOcclusion,
          onChanged: (v) =>
              _updateConfig(cfg.copyWith(enableDepthOcclusion: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Touch / S-Pen Ripple Refraction'),
          value: cfg.enableTouchRipple,
          onChanged: (v) => _updateConfig(cfg.copyWith(enableTouchRipple: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ambient Light (Lux) Auto-Relight'),
          value: cfg.enableAmbientLuxSync,
          onChanged: (v) =>
              _updateConfig(cfg.copyWith(enableAmbientLuxSync: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ultra HDR 1750-Nit Gain Map Export'),
          value: cfg.enableUltraHdrGainMap,
          onChanged: (v) =>
              _updateConfig(cfg.copyWith(enableUltraHdrGainMap: v)),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _applyLiveWallpaper,
          icon: const Icon(Icons.wallpaper_rounded),
          label: const Text('Apply 120Hz AGSL 2.5D Live Wallpaper'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _exportHdrAndLockStar,
          icon: const Icon(Icons.hdr_strong_rounded),
          label: const Text('Export Ultra HDR + LockStar PNG Cutout'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }

  Widget _sliderRow(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 140,
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
