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
  String? _lastRawPickedPath;
  List<HarmonyPalette> _palettes = [];
  List<MasterpieceSuggestion> _suggestions = [];
  bool _isProcessing = false;
  bool _isAskingGemini = false;
  bool _fullScreenPreview = false;
  bool _autoRemoveBgTextOnUpload = true;
  String _statusMessage = '';
  int _selectedTab = 2; // 0: Gallery, 1: AI, 2: Clock/Date, 3: Colors/Edit, 4: 3D/Apply
  int _fontTab = 0; // 0: DepthPix Comic, 1: iPhone, 2: Gujarati, 3: Studio
  String _selectedCategory = 'All';
  CanvasDragTarget _dragTarget = CanvasDragTarget.clock;
  String _geminiApiKey = '';

  static const _depthpixFonts = [
    ('Fredoka', 'Bubble Bold'),
    ('Titan One', 'Cartoon Heavy'),
    ('Bangers', 'Comic Slam'),
    ('Luckiest Guy', 'Poster Pop'),
    ('Permanent Marker', 'Brush Marker'),
    ('Rubik Bubbles', 'Bubbly 3D'),
  ];

  static const _iphoneFonts = [
    ('Inter', 'SF Pro Match'),
    ('Onest', 'SF Pro Exact'),
    ('Nunito', 'SF Rounded'),
    ('Newsreader', 'New York Serif'),
    ('DM Sans', 'iOS Clean'),
    ('Manrope', 'iOS Modern'),
  ];

  static const _gujaratiFonts = [
    ('Baloo Bhai 2', 'Baloo Bhai (બોલ્ડ)'),
    ('Shrikhand', 'Shrikhand (શ્રીખંડ)'),
    ('Noto Sans Gujarati', 'Noto Sans (સ્વચ્છ)'),
    ('Anek Gujarati', 'Anek (આધુનિક)'),
    ('Hind Vadodara', 'Hind Vadodara'),
    ('Noto Serif Gujarati', 'Noto Serif (ક્લાસિક)'),
    ('Rasa', 'Rasa (રસ)'),
  ];

  static const _studioFonts = [
    ('Playfair Display', 'Playfair'),
    ('Outfit', 'Outfit'),
    ('Anton', 'Anton'),
    ('Syne', 'Syne'),
    ('Space Grotesk', 'Space Grotesk'),
    ('Cinzel', 'Cinzel'),
    ('Bebas Neue', 'Bebas Neue'),
    ('Oswald', 'Oswald'),
    ('Bodoni Moda', 'Bodoni'),
    ('Orbitron', 'Orbitron'),
  ];

  static const _dateFormats = [
    ('dd MMM yyyy', '13 DEC 2026'),
    ('EEEE, d MMMM', 'Sunday, 13 December'),
    ('EEE, d MMM', 'Sun, 13 Dec'),
    ('dd . MM . yyyy', '13 . 12 . 2026'),
    ('MMMM d', 'December 13'),
    ('EEEE', 'Sunday'),
  ];

  @override
  void initState() {
    super.initState();
    _loadSavedKey();
    // Auto-load the bundled clean Panda 3D Live Wallpaper immediately on launch!
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _selectBuiltInWallpaper(WallpaperGalleryService.catalog.first);
    });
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
    _lastRawPickedPath = picked.path;
    await _loadAndAnalyzeImagePath(
      picked.path,
      removeBackgroundText: _autoRemoveBgTextOnUpload,
    );
  }

  Future<void> _rerunCleanBackgroundFonts({bool deepTopClean = false}) async {
    final src = _lastRawPickedPath ?? _config?.originalImagePath;
    if (src == null || src.isEmpty) return;
    await _loadAndAnalyzeImagePath(
      src,
      removeBackgroundText: true,
      cleanTopBackdrop: deepTopClean,
    );
  }

  Future<void> _selectBuiltInWallpaper(BuiltInWallpaperItem item) async {
    setState(() {
      _isProcessing = true;
      _statusMessage = item.bundledAssetPath != null
          ? 'Preparing "${item.title}" 3D Live Wallpaper...'
          : (item.isOfflineProcedural
              ? 'Generating high-res 3D "${item.title}"...'
              : 'Downloading "${item.title}"...');
    });
    try {
      final path = await WallpaperGalleryService.resolveWallpaperFile(item);
      _lastRawPickedPath = path;
      await _loadAndAnalyzeImagePath(path, removeBackgroundText: false);
    } catch (e) {
      setState(() => _isProcessing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load wallpaper: $e')),
        );
      }
    }
  }

  Future<void> _loadAndAnalyzeImagePath(
    String rawPath, {
    bool removeBackgroundText = false,
    bool cleanTopBackdrop = false,
  }) async {
    setState(() {
      _isProcessing = true;
      _statusMessage = removeBackgroundText
          ? 'Erasing background fonts/clocks & running 3D Depth AI...'
          : 'Running on-device 3D Subject Depth & Color Engine...';
    });

    try {
      final seg = await NativeDepthBridge.analyzeAndBuildDepthMap(
        rawPath,
        removeBackgroundText: removeBackgroundText,
        cleanTopBackdrop: cleanTopBackdrop,
      );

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
      });

      NativeDepthBridge.syncLiveWallpaperConfig(suggestions.first.config);

      if (mounted && removeBackgroundText) {
        final msg = cleanTopBackdrop
            ? 'Deep-cleaned top background & removed ${seg.removedTextBlocks} text blocks!'
            : (seg.removedTextBlocks > 0
                ? 'Auto-removed ${seg.removedTextBlocks} background text/clock blocks!'
                : 'No small OCR text found — use "Deep Clean Top" for giant graphic clocks.');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(behavior: SnackBarBehavior.floating, content: Text(msg)),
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
                'Gemini Vision analyzes your photo subject and colors to invent 4 bespoke DepthPix, iPhone, or Gujarati designs.',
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
                  hintText: 'e.g., Cute Panda Comic, iOS Long, Gujarati Royal...',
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
    if (key.isEmpty) return;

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
            'Tap "Set wallpaper" -> Lock & Home screen! Tip: Hide Samsung stock clock via Good Lock > LockStar.',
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
            'Saved ${out['hdrMode']} clean wallpaper + transparent PNG cutout to Pictures/MagicWall3D!',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // DepthPix Full-Screen Preview Mode (just like 1000509778.jpg!)
    if (_fullScreenPreview && _config != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            DepthCanvasPreview(
              config: _config!,
              dragTarget: _dragTarget,
              fullScreenClean: true,
              onDragDelta: (d) => _handleDrag(d),
              onPinchScale: (s) => _handlePinch(s),
            ),
            SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton.filledTonal(
                          onPressed: () =>
                              setState(() => _fullScreenPreview = false),
                          icon: const Icon(Icons.arrow_back),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              setState(() => _fullScreenPreview = false),
                          icon: const Icon(Icons.check_box, size: 18),
                          label: const Text('Preview'),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FilledButton.icon(
                        onPressed: _applyLiveWallpaper,
                        icon: const Icon(Icons.wallpaper_rounded),
                        label: const Text('Set as 3D Live Wallpaper'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 28, vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Magic Wall 3D v4',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (_config != null)
            TextButton.icon(
              onPressed: () => setState(() => _fullScreenPreview = true),
              icon: const Icon(Icons.check_box_outlined, size: 18),
              label: const Text('Preview', style: TextStyle(fontSize: 12)),
            ),
          if (_config != null)
            IconButton(
              tooltip: 'Set Live Wallpaper',
              icon: const Icon(Icons.wallpaper_rounded),
              onPressed: _applyLiveWallpaper,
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
                ? _buildWallpaperCatalogGrid(cs)
                : _buildStudioWorkspace(cs),
      ),
    );
  }

  void _handleDrag(Offset delta) {
    final cfg = _config!;
    switch (_dragTarget) {
      case CanvasDragTarget.clock:
        _updateConfig(cfg.copyWith(
          clockOffsetX: (cfg.clockOffsetX + delta.dx).clamp(-0.40, 0.40),
          clockOffsetY: (cfg.clockOffsetY + delta.dy).clamp(0.03, 0.68),
        ));
        break;
      case CanvasDragTarget.subject:
        _updateConfig(cfg.copyWith(
          subjectOffsetX: (cfg.subjectOffsetX + delta.dx).clamp(-0.45, 0.45),
          subjectOffsetY: (cfg.subjectOffsetY + delta.dy).clamp(-0.45, 0.45),
        ));
        break;
      case CanvasDragTarget.background:
        _updateConfig(cfg.copyWith(
          bgOffsetX: (cfg.bgOffsetX + delta.dx).clamp(-0.40, 0.40),
          bgOffsetY: (cfg.bgOffsetY + delta.dy).clamp(-0.40, 0.40),
        ));
        break;
    }
  }

  void _handlePinch(double scaleDelta) {
    final cfg = _config!;
    if (_dragTarget == CanvasDragTarget.subject) {
      _updateConfig(cfg.copyWith(
        subjectScale: (cfg.subjectScale * scaleDelta).clamp(0.55, 1.85),
      ));
    } else if (_dragTarget == CanvasDragTarget.background) {
      _updateConfig(cfg.copyWith(
        bgZoom: (cfg.bgZoom * scaleDelta).clamp(0.85, 2.50),
      ));
    } else {
      _updateConfig(cfg.copyWith(
        clockScale: (cfg.clockScale * scaleDelta).clamp(0.45, 1.85),
      ));
    }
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

  Widget _buildStudioWorkspace(ColorScheme cs) {
    final cfg = _config!;
    return Column(
      children: [
        // Top Quick Action Strip: Move Mode + Clock Front/Behind Toggle
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SegmentedButton<CanvasDragTarget>(
                segments: const [
                  ButtonSegment(
                      value: CanvasDragTarget.clock,
                      label: Text('Clock', style: TextStyle(fontSize: 11))),
                  ButtonSegment(
                      value: CanvasDragTarget.subject,
                      label: Text('Subject', style: TextStyle(fontSize: 11))),
                  ButtonSegment(
                      value: CanvasDragTarget.background,
                      label: Text('Photo', style: TextStyle(fontSize: 11))),
                ],
                selected: {_dragTarget},
                onSelectionChanged: (s) =>
                    setState(() => _dragTarget = s.first),
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: Icon(
                  cfg.clockInFront ? Icons.flip_to_front : Icons.layers,
                  size: 15,
                ),
                label: Text(cfg.clockInFront ? 'Front' : '3D Depth',
                    style: const TextStyle(fontSize: 11)),
                onPressed: () =>
                    _updateConfig(cfg.copyWith(clockInFront: !cfg.clockInFront)),
              ),
            ],
          ),
        ),

        // Interactive 2.5D Preview
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 42, vertical: 4),
            child: AspectRatio(
              aspectRatio: 9 / 19.5,
              child: DepthCanvasPreview(
                config: cfg,
                dragTarget: _dragTarget,
                onDragDelta: _handleDrag,
                onPinchScale: _handlePinch,
              ),
            ),
          ),
        ),

        // 5-Tab Studio Control Deck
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
                        icon: Icon(Icons.auto_awesome), label: 'Presets'),
                    NavigationDestination(
                        icon: Icon(Icons.schedule), label: 'Clock/Date'),
                    NavigationDestination(
                        icon: Icon(Icons.tune), label: 'Clean/Edit'),
                    NavigationDestination(
                        icon: Icon(Icons.wallpaper_rounded), label: 'Apply 3D'),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _pickFromGallery,
                  icon: const Icon(Icons.upload_rounded, size: 18),
                  label: const Text('Upload Photo / Screenshot'),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            scrollDirection: Axis.horizontal,
            itemCount: WallpaperGalleryService.categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final cat = WallpaperGalleryService.categories[i];
              return ChoiceChip(
                label: Text(cat, style: const TextStyle(fontSize: 11.5)),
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
                      if (item.bundledAssetPath != null)
                        Image.asset(item.bundledAssetPath!, fit: BoxFit.cover)
                      else if (item.imageUrl != null)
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
                              if (item.bundledAssetPath != null)
                                const Text(
                                  'CLEAN 3D',
                                  style: TextStyle(
                                      fontSize: 8,
                                      color: Color(0xFFFFEA00),
                                      fontWeight: FontWeight.w900),
                                )
                              else if (item.isOfflineProcedural)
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
        return _buildAiPresetsTab(cfg, cs);
      case 2:
        return _buildClockAndDateTab(cfg);
      case 3:
        return _buildCleanAndEditTab(cfg);
      case 4:
      default:
        return _build3DAndApplyTab(cfg);
    }
  }

  Widget _buildAiPresetsTab(DepthWallpaperConfig cfg, ColorScheme cs) {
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
              : 'Ask Gemini Vision AI Stylist'),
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
                            fontWeight: FontWeight.w700, fontSize: 13.5)),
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
              subtitle: Text(s.subtitle, style: const TextStyle(fontSize: 11.5)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 13),
              onTap: () => _updateConfig(s.config),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildClockAndDateTab(DepthWallpaperConfig cfg) {
    final activeFontList = _fontTab == 0
        ? _depthpixFonts
        : (_fontTab == 1
            ? _iphoneFonts
            : (_fontTab == 2 ? _gujaratiFonts : _studioFonts));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quick Lock Screen Style Presets',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ActionChip(
              label: const Text('DepthPix Stacked',
                  style: TextStyle(fontSize: 11.5)),
              onPressed: () => _updateConfig(cfg.copyWith(
                clockLayout: ClockLayoutStyle.depthpixBubbleStacked,
                fontFamily: 'Fredoka',
                clockScale: 1.28,
                clockStretchY: 1.06,
                clockOutlineWidth: 4.5,
                clockPrimaryColor: 0xFFFFFFFF,
                clockAccentColor: 0xFFFFEA00,
                clockOutlineColor: 0xFF111111,
                dateStyle: DateStylePreset.comicItalic,
              )),
            ),
            ActionChip(
              label: const Text('iOS Small', style: TextStyle(fontSize: 11.5)),
              onPressed: () => _updateConfig(cfg.copyWith(
                clockLayout: ClockLayoutStyle.iphoneSmallCompact,
                fontFamily: 'Inter',
                clockScale: 0.72,
                clockStretchY: 1.0,
                clockOutlineWidth: 0.0,
                clockRibbonEnabled: false,
              )),
            ),
            ActionChip(
              label: const Text('iOS Big', style: TextStyle(fontSize: 11.5)),
              onPressed: () => _updateConfig(cfg.copyWith(
                clockLayout: ClockLayoutStyle.iphoneBigBold,
                fontFamily: 'Inter',
                clockScale: 1.24,
                clockStretchY: 1.15,
                clockOutlineWidth: 0.0,
                clockRibbonEnabled: false,
              )),
            ),
            ActionChip(
              label: const Text('iOS Long', style: TextStyle(fontSize: 11.5)),
              onPressed: () => _updateConfig(cfg.copyWith(
                clockLayout: ClockLayoutStyle.iphoneLongStretch,
                fontFamily: 'Inter',
                clockScale: 1.08,
                clockStretchY: 1.90,
                clockOutlineWidth: 0.0,
                clockRibbonEnabled: false,
              )),
            ),
            ActionChip(
              label:
                  const Text('Liquid Glass', style: TextStyle(fontSize: 11.5)),
              onPressed: () => _updateConfig(cfg.copyWith(
                clockLayout: ClockLayoutStyle.iphoneLiquidGlass,
                fontFamily: 'Nunito',
                clockScale: 1.16,
                clockStretchY: 1.45,
                clockOpacity: 0.75,
                clockRibbonEnabled: false,
              )),
            ),
          ],
        ),

        const SizedBox(height: 10),
        Row(
          children: [
            const Text('Script:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(width: 10),
            Expanded(
              child: SegmentedButton<ClockScriptMode>(
                segments: const [
                  ButtonSegment(
                      value: ClockScriptMode.english,
                      label: Text('English (06:21)',
                          style: TextStyle(fontSize: 11.5))),
                  ButtonSegment(
                      value: ClockScriptMode.gujarati,
                      label: Text('ગુજરાતી (૦૬:૨૧)',
                          style: TextStyle(fontSize: 11.5))),
                ],
                selected: {cfg.clockScript},
                onSelectionChanged: (s) {
                  final nextScript = s.first;
                  final autoFont = nextScript == ClockScriptMode.gujarati &&
                          !_gujaratiFonts.any((g) => g.$1 == cfg.fontFamily)
                      ? 'Baloo Bhai 2'
                      : cfg.fontFamily;
                  setState(() {
                    if (nextScript == ClockScriptMode.gujarati) _fontTab = 2;
                  });
                  _updateConfig(cfg.copyWith(
                    clockScript: nextScript,
                    fontFamily: autoFont,
                  ));
                },
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
            ),
          ],
        ),

        const Divider(),
        const Text('All 15 Inbuilt Clock Layouts',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ClockLayoutStyle.values.map((style) {
            return ChoiceChip(
              label: Text(_prettyEnum(style.name),
                  style: const TextStyle(fontSize: 11)),
              selected: cfg.clockLayout == style,
              onSelected: (_) => _updateConfig(cfg.copyWith(
                clockLayout: style,
                clockOutlineWidth: style == ClockLayoutStyle.depthpixBubbleStacked
                    ? 4.5
                    : (style == ClockLayoutStyle.hollowOutline ? 2.6 : 0.0),
              )),
            );
          }).toList(),
        ),

        const SizedBox(height: 12),
        const Text('Fonts (Comic / iPhone / ગુજરાતી / Custom .TTF)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(
                value: 0, label: Text('Comic', style: TextStyle(fontSize: 10.5))),
            ButtonSegment(
                value: 1,
                label: Text('iPhone', style: TextStyle(fontSize: 10.5))),
            ButtonSegment(
                value: 2,
                label: Text('ગુજરાતી', style: TextStyle(fontSize: 10.5))),
            ButtonSegment(
                value: 3,
                label: Text('Studio', style: TextStyle(fontSize: 10.5))),
          ],
          selected: {_fontTab},
          onSelectionChanged: (s) => setState(() => _fontTab = s.first),
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ...activeFontList.map((f) => ChoiceChip(
                  label: Text(f.$2, style: const TextStyle(fontSize: 11.5)),
                  selected: cfg.fontFamily == f.$1,
                  onSelected: (_) => _updateConfig(
                      cfg.copyWith(fontFamily: f.$1, clearCustomFont: true)),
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
        _sliderRow('Clock Size', cfg.clockScale, 0.45, 1.85,
            (v) => _updateConfig(cfg.copyWith(clockScale: v))),
        _sliderRow('Long Stretch Height', cfg.clockStretchY, 0.75, 2.40,
            (v) => _updateConfig(cfg.copyWith(clockStretchY: v))),
        _sliderRow('Outline Width', cfg.clockOutlineWidth, 0.0, 7.0,
            (v) => _updateConfig(cfg.copyWith(clockOutlineWidth: v))),
        _sliderRow(
            'Thickness (Weight)',
            cfg.clockWeight.toDouble(),
            100,
            900,
            (v) => _updateConfig(
                cfg.copyWith(clockWeight: (v / 100).round() * 100))),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Vertical Center Strip Behind Clock'),
          value: cfg.clockRibbonEnabled,
          onChanged: (v) => _updateConfig(cfg.copyWith(clockRibbonEnabled: v)),
        ),
        if (cfg.clockRibbonEnabled)
          _sliderRow('Strip Opacity', cfg.clockRibbonOpacity, 0.05, 0.65,
              (v) => _updateConfig(cfg.copyWith(clockRibbonOpacity: v))),

        const Divider(),
        const Text('Date Style & Format',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: DateStylePreset.values
              .map((ds) => ChoiceChip(
                    label: Text(_prettyEnum(ds.name),
                        style: const TextStyle(fontSize: 11.5)),
                    selected: cfg.dateStyle == ds,
                    onSelected: (_) =>
                        _updateConfig(cfg.copyWith(dateStyle: ds)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 6),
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
        _sliderRow('Date Size', cfg.dateScale, 0.65, 1.75,
            (v) => _updateConfig(cfg.copyWith(dateScale: v))),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('24-Hour Clock'),
          value: cfg.is24HourFormat,
          onChanged: (v) => _updateConfig(cfg.copyWith(is24HourFormat: v)),
        ),
      ],
    );
  }

  Widget _buildCleanAndEditTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ON-DEVICE BACKGROUND TEXT / CLOCK REMOVER!
        const Text('Remove Background Fonts / Clocks (On-Device AI)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Auto-erase background text on upload'),
          value: _autoRemoveBgTextOnUpload,
          onChanged: (v) => setState(() => _autoRemoveBgTextOnUpload = v),
        ),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () =>
                    _rerunCleanBackgroundFonts(deepTopClean: false),
                icon: const Icon(Icons.auto_fix_high, size: 17),
                label: const Text('Erase Text/Clocks',
                    style: TextStyle(fontSize: 12)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _rerunCleanBackgroundFonts(deepTopClean: true),
                icon: const Icon(Icons.cleaning_services_outlined, size: 17),
                label: const Text('Deep Clean Top',
                    style: TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),

        const Divider(),
        const Text('Hours Color (Top Digits)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        _colorRow(
          cfg.clockPrimaryColor,
          (c) => _updateConfig(cfg.copyWith(clockPrimaryColor: c)),
        ),
        const SizedBox(height: 10),
        const Text('Minutes Color (Bottom Digits)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        _colorRow(
          cfg.clockAccentColor,
          (c) => _updateConfig(cfg.copyWith(clockAccentColor: c)),
        ),
        const SizedBox(height: 10),
        const Text('Outline & Date Color',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        _colorRow(
          cfg.clockOutlineColor,
          (c) => _updateConfig(
              cfg.copyWith(clockOutlineColor: c, dateColor: c)),
        ),

        const Divider(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Subject & Photo Resize / Blur',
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
        _sliderRow('Photo Zoom In/Out', cfg.bgZoom, 0.85, 2.40,
            (v) => _updateConfig(cfg.copyWith(bgZoom: v))),
        _sliderRow('Background Blur', cfg.backgroundBlurSigma, 0.0, 28.0,
            (v) => _updateConfig(cfg.copyWith(backgroundBlurSigma: v))),
        _sliderRow('Background Dimming', cfg.backgroundDimming, 0.0, 0.60,
            (v) => _updateConfig(cfg.copyWith(backgroundDimming: v))),

        const Divider(),
        const Text('Optional Frames & LUTs',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: FrameStylePreset.values
              .map((f) => ChoiceChip(
                    label: Text(_prettyEnum(f.name),
                        style: const TextStyle(fontSize: 11)),
                    selected: cfg.frameStyle == f,
                    onSelected: (_) =>
                        _updateConfig(cfg.copyWith(frameStyle: f)),
                  ))
              .toList(),
        ),
        const SizedBox(height: 8),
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
      ],
    );
  }

  Widget _colorRow(int currentArgb, ValueChanged<int> onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        const Color(0xFFFFFFFF),
        const Color(0xFFFFEA00),
        const Color(0xFF111111),
        ...ColorHarmonyEngine.manualSwatches.skip(2),
      ].map((col) {
        final selected = currentArgb == col.toARGB32();
        return GestureDetector(
          onTap: () => onPick(col.toARGB32()),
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
    );
  }

  Widget _build3DAndApplyTab(DepthWallpaperConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sliderRow('3D Tilt Movement', cfg.parallaxStrength, 0.0, 1.0,
            (v) => _updateConfig(cfg.copyWith(parallaxStrength: v))),
        _sliderRow('3D Normal Relight', cfg.relightingIntensity, 0.0, 1.0,
            (v) => _updateConfig(cfg.copyWith(relightingIntensity: v))),
        _sliderRow('Depth Mist / Fog', cfg.atmosphericFogIntensity, 0.0, 1.0,
            (v) => _updateConfig(cfg.copyWith(atmosphericFogIntensity: v))),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enable 3D Subject Depth Layer'),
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
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _applyLiveWallpaper,
          icon: const Icon(Icons.wallpaper_rounded),
          label: const Text('Set as 120Hz 3D Live Wallpaper'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 15),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _exportHdrAndLockStar,
          icon: const Icon(Icons.hdr_strong_rounded),
          label: const Text('Export Clean Wallpaper + PNG Cutout'),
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
          width: 144,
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
