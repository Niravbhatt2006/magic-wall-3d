import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/depth_wallpaper_config.dart';
import '../services/color_harmony_engine.dart';
import '../services/native_depth_bridge.dart';
import '../services/smart_suggestion_wizard.dart';
import '../services/wallpaper_gallery_service.dart';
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
  bool _isAskingGemini = false;
  String _statusMessage = '';
  int _selectedTab = 0; // 0: Gallery, 1: AI, 2: Clock/Date, 3: Resize/Style, 4: 3D/Apply
  String _selectedCategory = 'All';
  CanvasDragTarget _dragTarget = CanvasDragTarget.clock;
  String _geminiApiKey = '';

  static const _allFonts = [
    'Playfair Display',
    'Outfit',
    'Anton',
    'Syne',
    'Space Grotesk',
    'Cinzel',
    'Bebas Neue',
    'Oswald',
    'Bodoni Moda',
    'Orbitron',
    'Montserrat',
    'Abril Fatface',
  ];

  static const _dateFormats = [
    ('EEEE, d MMMM', 'Friday, 11 December'),
    ('EEE, d MMM', 'Fri, 11 Dec'),
    ('dd . MM . yyyy', '11 . 12 . 2026'),
    ('MMMM d', 'December 11'),
    ('EEE • dd/MM', 'Fri • 11/12'),
    ('EEEE', 'Friday'),
  ];

  @override
  void initState() {
    super.initState();
    _loadSavedKey();
  }

  Future<void> _loadSavedKey() async {
    final k = await NativeDepthBridge.loadGeminiApiKey();
    if (mounted) setState(() => _geminiApiKey = k);
  }

  Future<void> _pickFromGallery() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 98,
    );
    if (picked == null) return;
    await _loadAndAnalyzeImagePath(picked.path);
  }

  Future<void> _selectBuiltInWallpaper(BuiltInWallpaperItem item) async {
    setState(() {
      _isProcessing = true;
      _statusMessage = item.isOfflineProcedural
          ? 'Generating high-res 3D "${item.title}"...'
          : 'Downloading "${item.title}"...';
    });
    try {
      final path = await WallpaperGalleryService.resolveWallpaperFile(item);
      await _loadAndAnalyzeImagePath(path);
    } catch (e) {
      setState(() => _isProcessing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load wallpaper: $e')),
        );
      }
    }
  }

  Future<void> _loadAndAnalyzeImagePath(String rawPath) async {
    setState(() {
      _isProcessing = true;
      _statusMessage =
          'Fixing EXIF orientation & running on-device Neural 2.5D Depth...';
    });

    try {
      final seg = await NativeDepthBridge.analyzeAndBuildDepthMap(rawPath);

      setState(() {
        _statusMessage = 'Computing Material HCT Color Harmony & AI Layouts...';
      });
      final palettes =
          await ColorHarmonyEngine.analyzeImage(seg.normalizedImagePath);

      final suggestions = SmartSuggestionWizard.generateLocalSuggestions(
        originalImagePath: seg.normalizedImagePath,
        foregroundCutoutPath: seg.foregroundCutoutPath,
        depthMapPath: seg.depthMapPath,
        depthEngineUsed: seg.depthEngineUsed,
        imageWidth: seg.imageWidth,
        imageHeight: seg.imageHeight,
        subjectBounds: seg.subjectBounds,
        labels: seg.labels,
        palettes: palettes,
      );

      setState(() {
        _palettes = palettes;
        _suggestions = suggestions;
        _config = suggestions.first.config;
        _isProcessing = false;
        _selectedTab = 1; // Jump straight into AI Suggestions
      });

      NativeDepthBridge.syncLiveWallpaperConfig(suggestions.first.config);

      if (mounted) {
        final highWarn = seg.subjectBounds.top < 0.24
            ? ' • Tip: Tap "Clock Front" or drag Subject down!'
            : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Ready (${seg.imageWidth}×${seg.imageHeight}) • ${suggestions.first.config.detectedArchetype}$highWarn',
            ),
          ),
        );
      }
    } catch (e) {
      setState(() => _isProcessing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Processing error: $e')),
        );
      }
    }
  }

  Future<void> _launchGeminiStylistDialog() async {
    if (_config == null) return;
    final keyController = TextEditingController(text: _geminiApiKey);
    final moodController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.auto_awesome, color: Color(0xFFB388FF)),
            SizedBox(width: 8),
            Text('Gemini Vision AI Stylist'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Gemini Vision analyzes your photo subject, clothing, and lighting to invent 4 bespoke clock, date, color, frame & blur designs.',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: keyController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Google AI Studio API Key (Free)',
                  hintText: 'AIza...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: moodController,
                decoration: const InputDecoration(
                  labelText: 'Optional Mood / Style Prompt',
                  hintText: 'e.g., Luxury Vogue, Cyber Neon, Clean Minimal...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.auto_awesome, size: 16),
            label: const Text('Generate AI Styles'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final key = keyController.text.trim();
    if (key.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('Get a free key at aistudio.google.com and paste it.')),
        );
      }
      return;
    }

    await NativeDepthBridge.saveGeminiApiKey(key);
    setState(() {
      _geminiApiKey = key;
      _isAskingGemini = true;
    });

    try {
      final aiPicks = await SmartSuggestionWizard.askGeminiVisionStylist(
        apiKey: key,
        baseConfig: _config!,
        userMoodPrompt: moodController.text,
      );
      setState(() {
        _suggestions = [...aiPicks, ..._suggestions.take(3)];
        _config = aiPicks.first.config;
        _isAskingGemini = false;
      });
      NativeDepthBridge.syncLiveWallpaperConfig(aiPicks.first.config);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Gemini AI crafted 4 bespoke styles for your photo!'),
          ),
        );
      }
    } catch (e) {
      setState(() => _isAskingGemini = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gemini AI error: $e')),
        );
      }
    }
  }

  Future<void> _importCustomFont() async {
    if (_config == null) return;
    final res = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['ttf', 'otf'],
    );
    final path = res?.path;
    if (path == null) return;

    final loader = FontLoader('CustomUserFont');
    final bytes = await File(path).readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();

    _updateConfig(_config!.copyWith(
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
            'Applied! On One UI 9.0, hide the stock clock via Good Lock > LockStar if you want only Magic Wall 3D clock.',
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
            'Saved ${out['hdrMode']} wallpaper + PNG cutout to Pictures/MagicWall3D!',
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
          'Magic Wall 3D v3',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (_config != null)
            TextButton.icon(
              onPressed: () => _updateConfig(
                _config!.copyWith(clockInFront: !_config!.clockInFront),
              ),
              icon: Icon(
                _config!.clockInFront ? Icons.flip_to_front : Icons.layers,
                size: 18,
              ),
              label: Text(
                _config!.clockInFront ? 'Clock: Front' : 'Clock: 3D Depth',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          IconButton(
            tooltip: 'Upload from phone gallery',
            icon: const Icon(Icons.add_photo_alternate_outlined),
            onPressed: _pickFromGallery,
          ),
        ],
      ),
      body: SafeArea(
        child: _isProcessing
            ? _buildLoadingView()
            : _config == null
                ? _buildGalleryHome(cs)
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
            const SizedBox(height: 18),
            Text(_statusMessage, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  /// Rich start screen with Upload CTA + Built-in Vast Wallpaper Gallery!
  Widget _buildGalleryHome(ColorScheme cs) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  cs.primaryContainer.withValues(alpha: 0.65),
                  cs.tertiaryContainer.withValues(alpha: 0.45),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_motion_rounded, size: 38),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Upload Photo or Pick a Studio Wallpaper',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '10 Clock Styles • 6 Date Styles • 8 Frames • Subject Zoom & AI Stylist',
                        style: TextStyle(
                            fontSize: 11.5, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _pickFromGallery,
                  icon: const Icon(Icons.upload_rounded, size: 18),
                  label: const Text('Upload'),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: _buildWallpaperCatalogGrid(cs)),
      ],
    );
  }

  Widget _buildStudioWorkspace(ColorScheme cs) {
    final cfg = _config!;
    return Column(
      children: [
        // Quick Drag-Mode Pill Bar right above preview
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SegmentedButton<CanvasDragTarget>(
                segments: const [
                  ButtonSegment(
                      value: CanvasDragTarget.clock,
                      label: Text('Move Clock', style: TextStyle(fontSize: 11)),
                      icon: Icon(Icons.schedule, size: 14)),
                  ButtonSegment(
                      value: CanvasDragTarget.subject,
                      label:
                          Text('Move Subject', style: TextStyle(fontSize: 11)),
                      icon: Icon(Icons.person_pin, size: 14)),
                  ButtonSegment(
                      value: CanvasDragTarget.background,
                      label: Text('Move Photo', style: TextStyle(fontSize: 11)),
                      icon: Icon(Icons.crop_free, size: 14)),
                ],
                selected: {_dragTarget},
                onSelectionChanged: (s) =>
                    setState(() => _dragTarget = s.first),
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ),

        // Live Interactive 2.5D Preview (Supports Drag + Pinch Zoom!)
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 38, vertical: 4),
            child: AspectRatio(
              aspectRatio: 9 / 19.5,
              child: DepthCanvasPreview(
                config: cfg,
                dragTarget: _dragTarget,
                onDragDelta: (delta) {
                  switch (_dragTarget) {
                    case CanvasDragTarget.clock:
                      _updateConfig(cfg.copyWith(
                        clockOffsetX:
                            (cfg.clockOffsetX + delta.dx).clamp(-0.40, 0.40),
                        clockOffsetY:
                            (cfg.clockOffsetY + delta.dy).clamp(0.05, 0.68),
                      ));
                      break;
                    case CanvasDragTarget.subject:
                      _updateConfig(cfg.copyWith(
                        subjectOffsetX:
                            (cfg.subjectOffsetX + delta.dx).clamp(-0.45, 0.45),
                        subjectOffsetY:
                            (cfg.subjectOffsetY + delta.dy).clamp(-0.45, 0.45),
                      ));
                      break;
                    case CanvasDragTarget.background:
                      _updateConfig(cfg.copyWith(
                        bgOffsetX:
                            (cfg.bgOffsetX + delta.dx).clamp(-0.40, 0.40),
                        bgOffsetY:
                            (cfg.bgOffsetY + delta.dy).clamp(-0.40, 0.40),
                      ));
                      break;
                  }
                },
                onPinchScale: (scaleDelta) {
                  if (_dragTarget == CanvasDragTarget.subject) {
                    _updateConfig(cfg.copyWith(
                      subjectScale:
                          (cfg.subjectScale * scaleDelta).clamp(0.55, 1.85),
                    ));
                  } else if (_dragTarget == CanvasDragTarget.background) {
                    _updateConfig(cfg.copyWith(
                      bgZoom: (cfg.bgZoom * scaleDelta).clamp(0.85, 2.50),
                    ));
                  } else {
                    _updateConfig(cfg.copyWith(
                      clockScale:
                          (cfg.clockScale * scaleDelta).clamp(0.55, 1.75),
                    ));
                  }
                },
              ),
            ),
          ),
        ),

        // 5-Tab Full Customization Deck
        Expanded(
          flex: 5,
          child: Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(26)),
            ),
            child: Column(
              children: [
                NavigationBar(
                  height: 58,
                  selectedIndex: _selectedTab,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedTab = i),
                  destinations: const [
                    NavigationDestination(
                        icon: Icon(Icons.photo_library_outlined),
                        label: 'Gallery'),
                    NavigationDestination(
                        icon: Icon(Icons.auto_awesome), label: 'AI Stylist'),
                    NavigationDestination(
                        icon: Icon(Icons.schedule), label: 'Clock/Date'),
                    NavigationDestination(
                        icon: Icon(Icons.tune), label: 'Resize/Edit'),
                    NavigationDestination(
                        icon: Icon(Icons.view_in_ar), label: '3D/Apply'),
                  ],
                ),
                Expanded(
                  child: _selectedTab == 0
                      ? _buildWallpaperCatalogGrid(cs)
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                          child: _buildActiveControlTab(cfg, cs),
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWallpaperCatalogGrid(ColorScheme cs) {
    final filtered = _selectedCategory == 'All'
        ? WallpaperGalleryService.catalog
        : WallpaperGalleryService.catalog
            .where((w) => w.category == _selectedCategory)
            .toList();

    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            scrollDirection: Axis.horizontal,
            itemCount: WallpaperGalleryService.categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final cat = WallpaperGalleryService.categories[i];
              return ChoiceChip(
                label: Text(cat, style: const TextStyle(fontSize: 12)),
                selected: _selectedCategory == cat,
                onSelected: (_) => setState(() => _selectedCategory = cat),
              );
            },
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.62,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: filtered.length,
            itemBuilder: (_, i) {
              final item = filtered[i];
              return GestureDetector(
                onTap: () => _selectBuiltInWallpaper(item),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: item.previewColors,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                      if (item.imageUrl != null)
                        Image.network(
                          item.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.transparent, Colors.black87],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (item.isOfflineProcedural)
                                const Text(
                                  'OFFLINE 3D',
                                  style: TextStyle(
                                      fontSize: 8,
                                      color: Color(0xFF64FFDA),
                                      fontWeight: FontWeight.w800),
                                ),
                              Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildActiveControlTab(DepthWallpaperConfig cfg, ColorScheme cs) {
    switch (_selectedTab) {
      case 1:
        return _buildAiWizardTab(cfg, cs);
      case 2:
        return _buildClockAndDateTab(cfg);
      case 3:
        return _buildResizeBlurFramesTab(cfg);
      case 4:
      default:
        return _build3DAndApplyTab(cfg);
    }
  }

  Widget _buildAiWizardTab(DepthWallpaperConfig cfg, ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          onPressed: _isAskingGemini ? null : _launchGeminiStylistDialog,
          icon: _isAskingGemini
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.auto_awesome),
          label: Text(_isAskingGemini
              ? 'Gemini AI is designing 4 custom styles...'
              : 'Ask Gemini Vision AI Stylist (Custom Prompt)'),
        ),
        const SizedBox(height: 10),
        ..._suggestions.map(
          (s) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Row(
                children: [
                  Expanded(
                    child: Text(s.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14)),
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
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: cs.onPrimaryContainer),
                    ),
                  ),
                ],
              ),
              subtitle: Text(s.subtitle, style: const TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 13),
              onTap: () => _updateConfig(s.config),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildClockAndDateTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // SOLVES: Bring Clock Front vs 3D Behind Subject!
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bring Clock to Front (Always Visible)'),
          subtitle: const Text(
              'Turn ON if portrait/subject hides the clock; OFF for 3D depth overlap'),
          value: cfg.clockInFront,
          onChanged: (v) => _updateConfig(cfg.copyWith(clockInFront: v)),
        ),

        const Divider(),
        const Text('Inbuilt Clock Styles (10 Layouts)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ClockLayoutStyle.values.map((style) {
            return ChoiceChip(
              label: Text(_prettyEnum(style.name),
                  style: const TextStyle(fontSize: 11.5)),
              selected: cfg.clockLayout == style,
              onSelected: (_) => _updateConfig(cfg.copyWith(
                clockLayout: style,
                clockGlassBlur: style == ClockLayoutStyle.glassCard ? 14.0 : 0.0,
              )),
            );
          }).toList(),
        ),

        const SizedBox(height: 12),
        const Text('Fonts (12 Curated + Custom .TTF/.OTF)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ..._allFonts.map((f) => ChoiceChip(
                  label: Text(f, style: const TextStyle(fontSize: 11.5)),
                  selected: cfg.fontFamily == f,
                  onSelected: (_) => _updateConfig(
                      cfg.copyWith(fontFamily: f, clearCustomFont: true)),
                )),
            ActionChip(
              avatar: const Icon(Icons.font_download_outlined, size: 15),
              label: const Text('Import .TTF/.OTF',
                  style: TextStyle(fontSize: 11.5)),
              onPressed: _importCustomFont,
            ),
          ],
        ),

        const SizedBox(height: 10),
        _sliderRow('Clock Size', cfg.clockScale, 0.55, 1.75,
            (v) => _updateConfig(cfg.copyWith(clockScale: v))),
        _sliderRow('Clock Height Stretch', cfg.clockStretchY, 0.75, 1.65,
            (v) => _updateConfig(cfg.copyWith(clockStretchY: v))),
        _sliderRow('Clock Opacity', cfg.clockOpacity, 0.25, 1.0,
            (v) => _updateConfig(cfg.copyWith(clockOpacity: v))),
        _sliderRow('Outline Stroke', cfg.clockOutlineWidth, 0.0, 4.0,
            (v) => _updateConfig(cfg.copyWith(clockOutlineWidth: v))),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('24-Hour Clock'),
          value: cfg.is24HourFormat,
          onChanged: (v) => _updateConfig(cfg.copyWith(is24HourFormat: v)),
        ),

        const Divider(),
        const Text('Date Style & Layout',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: DateStylePreset.values.map((ds) {
            return ChoiceChip(
              label: Text(_prettyEnum(ds.name),
                  style: const TextStyle(fontSize: 11.5)),
              selected: cfg.dateStyle == ds,
              onSelected: (_) => _updateConfig(cfg.copyWith(dateStyle: ds)),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        const Text('Date Position',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: DatePosition.values
              .map((dp) => ChoiceChip(
                    label: Text(_prettyEnum(dp.name),
                        style: const TextStyle(fontSize: 11.5)),
                    selected: cfg.datePosition == dp,
                    onSelected: (_) =>
                        _updateConfig(cfg.copyWith(datePosition: dp)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 8),
        const Text('Date Format',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _dateFormats
              .map((df) => ChoiceChip(
                    label: Text(df.$2, style: const TextStyle(fontSize: 11)),
                    selected: cfg.dateFormat == df.$1,
                    onSelected: (_) =>
                        _updateConfig(cfg.copyWith(dateFormat: df.$1)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 6),
        _sliderRow('Date Size', cfg.dateScale, 0.65, 1.75,
            (v) => _updateConfig(cfg.copyWith(dateScale: v))),
      ],
    );
  }

  Widget _buildResizeBlurFramesTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Subject & Photo Resize / Zoom',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            TextButton(
              onPressed: () => _updateConfig(cfg.copyWith(
                bgZoom: 1.0,
                bgOffsetX: 0.0,
                bgOffsetY: 0.0,
                subjectScale: 1.0,
                subjectOffsetX: 0.0,
                subjectOffsetY: 0.0,
              )),
              child: const Text('Reset Zoom'),
            ),
          ],
        ),
        _sliderRow('Subject Zoom In/Out', cfg.subjectScale, 0.55, 1.85,
            (v) => _updateConfig(cfg.copyWith(subjectScale: v))),
        _sliderRow('Subject Up / Down', cfg.subjectOffsetY, -0.40, 0.40,
            (v) => _updateConfig(cfg.copyWith(subjectOffsetY: v))),
        _sliderRow('Subject Left / Right', cfg.subjectOffsetX, -0.40, 0.40,
            (v) => _updateConfig(cfg.copyWith(subjectOffsetX: v))),
        _sliderRow('Photo Zoom In/Out', cfg.bgZoom, 0.85, 2.40,
            (v) => _updateConfig(cfg.copyWith(bgZoom: v))),

        const Divider(),
        const Text('Manual Background Blur & Grading',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        _sliderRow('Background Blur', cfg.backgroundBlurSigma, 0.0, 28.0,
            (v) => _updateConfig(cfg.copyWith(backgroundBlurSigma: v))),
        _sliderRow('Background Dimming', cfg.backgroundDimming, 0.0, 0.60,
            (v) => _updateConfig(cfg.copyWith(backgroundDimming: v))),
        _sliderRow('Subject Vibrance', cfg.subjectVibrance, 0.6, 1.55,
            (v) => _updateConfig(cfg.copyWith(subjectVibrance: v))),
        _sliderRow('Subject Rim Glow', cfg.subjectRimGlowIntensity, 0.0, 1.0,
            (v) => _updateConfig(cfg.copyWith(subjectRimGlowIntensity: v))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: BackgroundLutPreset.values
              .map((lut) => ChoiceChip(
                    label: Text(_prettyEnum(lut.name),
                        style: const TextStyle(fontSize: 11)),
                    selected: cfg.backgroundLut == lut,
                    onSelected: (_) =>
                        _updateConfig(cfg.copyWith(backgroundLut: lut)),
                  ))
              .toList(),
        ),

        const Divider(),
        const Text('Optional Frames & Borders',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: FrameStylePreset.values
              .map((f) => ChoiceChip(
                    label: Text(_prettyEnum(f.name),
                        style: const TextStyle(fontSize: 11.5)),
                    selected: cfg.frameStyle == f,
                    onSelected: (_) =>
                        _updateConfig(cfg.copyWith(frameStyle: f)),
                  ))
              .toList(),
        ),
        if (cfg.frameStyle != FrameStylePreset.none)
          _sliderRow('Frame Thickness', cfg.frameThickness, 0.5, 3.0,
              (v) => _updateConfig(cfg.copyWith(frameThickness: v))),

        const Divider(),
        const Text('Auto HCT Harmonies',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        SizedBox(
          height: 54,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _palettes.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final p = _palettes[i];
              return GestureDetector(
                onTap: () => _updateConfig(cfg.copyWith(
                  clockPrimaryColor: p.clockPrimary.toARGB32(),
                  clockAccentColor: p.clockAccent.toARGB32(),
                  dateColor: p.clockAccent.toARGB32(),
                  frameColor: p.clockPrimary.toARGB32(),
                  subjectRimGlowColor: p.rimGlow.toARGB32(),
                )),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(radius: 10, backgroundColor: p.clockPrimary),
                      const SizedBox(width: 5),
                      CircleAvatar(radius: 8, backgroundColor: p.clockAccent),
                      const SizedBox(width: 6),
                      Text(p.name, style: const TextStyle(fontSize: 11.5)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 10),
        const Text('Manual Clock / Date / Frame Color Picker',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ColorHarmonyEngine.manualSwatches.map((col) {
            final selected = cfg.clockPrimaryColor == col.toARGB32();
            return GestureDetector(
              onTap: () => _updateConfig(cfg.copyWith(
                clockPrimaryColor: col.toARGB32(),
                dateColor: col.toARGB32(),
                frameColor: col.toARGB32(),
              )),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: col,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? Colors.deepPurpleAccent : Colors.white38,
                    width: selected ? 3 : 1,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _build3DAndApplyTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sliderRow('2.5D Movement / Tilt', cfg.parallaxStrength, 0.0, 1.0,
            (v) => _updateConfig(cfg.copyWith(parallaxStrength: v))),
        _sliderRow('3D Normal Relight', cfg.relightingIntensity, 0.0, 1.0,
            (v) => _updateConfig(cfg.copyWith(relightingIntensity: v))),
        _sliderRow('Depth Mist / Fog', cfg.atmosphericFogIntensity, 0.0, 1.0,
            (v) => _updateConfig(cfg.copyWith(atmosphericFogIntensity: v))),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enable 3D Subject Cutout Layer'),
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
          title: const Text('Ambient Room Light (Lux) Relight'),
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
          label: const Text('Apply 120Hz 2.5D Live Wallpaper'),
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
          width: 142,
          child: Text(label, style: const TextStyle(fontSize: 12.5)),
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

  String _prettyEnum(String camel) {
    final spaced = camel.replaceAllMapped(
      RegExp(r'([A-Z])'),
      (m) => ' ${m.group(0)}',
    );
    return spaced[0].toUpperCase() + spaced.substring(1);
  }
}
