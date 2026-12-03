import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/translate_config.dart';
import '../models/game.dart';
import '../services/i18n.dart';
import '../services/settings_store.dart';
import '../services/studio_service.dart';
import '../services/translate_service.dart';

/// Edit teks yang terbaca dari satu gambar, lalu gambar ulang.
class ImageEditorScreen extends StatefulWidget {
  const ImageEditorScreen({super.key, required this.game, required this.file});
  final Game game;
  final String file;
  @override
  State<ImageEditorScreen> createState() => _ImageEditorScreenState();
}

class _Region {
  _Region(this.id, this.original, String translated) : controller = TextEditingController(text: translated), saved = translated;
  final int id;
  final String original;
  final TextEditingController controller;
  String saved;
}

class _ImageEditorScreenState extends State<ImageEditorScreen> {
  final _regions = <_Region>[];
  bool _loading = true;
  bool _busy = false;
  bool _showOriginal = false;
  int _stamp = 0;
  String _path = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final r in _regions) {
      r.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchRegions() async {
    final rows = await StudioService.regions(widget.game.id, widget.file);
    for (final r in _regions) {
      r.controller.dispose();
    }
    _regions
      ..clear()
      ..addAll(rows.map((e) => _Region((e['id'] as num).toInt(), e['original'] as String, e['translated'] as String)));
  }

  Future<void> _load() async {
    await _fetchRegions();
    await _loadPath();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadPath() async {
    _path = await StudioService.imagePath(widget.game, widget.file, original: _showOriginal);
    if (mounted) setState(() {});
  }

  /// Simpan teks yang kamu ubah, supaya tidak hilang dan tidak ditimpa terjemahan otomatis.
  Future<void> _saveEdits() async {
    for (final r in _regions) {
      final t = r.controller.text;
      if (t != r.saved) {
        await StudioService.updateRegion(r.id, t);
        r.saved = t;
      }
    }
  }

  Future<void> _waitIdle() async {
    for (var i = 0; i < 160; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final st = await StudioService.status();
      if (st['running'] != true) break;
    }
  }

  Future<void> _saveAndRender() async {
    final messenger = ScaffoldMessenger.of(context);
    final done = context.t('Gambar diperbarui', 'Image updated');
    final fail = context.t('Gagal', 'Failed');
    setState(() => _busy = true);
    try {
      await _saveEdits();
      await StudioService.startApplyImages(widget.game, only: widget.file);
      await _waitIdle();
      imageCache.clear();
      imageCache.clearLiveImages();
      _stamp++;
      _showOriginal = false;
      await _loadPath();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on PlatformException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message ?? fail), backgroundColor: Colors.red.shade700));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Terjemahkan hanya gambar ini. Teks yang sudah kamu edit tidak ditimpa.
  Future<void> _translateThis() async {
    final messenger = ScaffoldMessenger.of(context);
    final s = context.read<SettingsStore>();
    final off = context.t('Layanan terjemahan belum diaktifkan di versi app ini.', 'The translation service is not enabled in this app version.');
    final fail = context.t('Gagal', 'Failed');
    if (!TranslateConfig.ready) {
      messenger.showSnackBar(SnackBar(content: Text(off)));
      return;
    }
    TranslateService.appLang = s.appLang;
    setState(() => _busy = true);
    try {
      await _saveEdits();
      await TranslateService.translateImages(widget.game, s, files: [widget.file]);
      await _waitIdle();
      await _fetchRegions();
    } on PlatformException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message ?? fail), backgroundColor: Colors.red.shade700));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsStore>();
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(150);
    return Scaffold(
      appBar: AppBar(title: Text(widget.file.split('/').last, overflow: TextOverflow.ellipsis)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: true, label: Text(context.t('Asli', 'Original'))),
                    ButtonSegment(value: false, label: Text(context.t('Hasil', 'Result'))),
                  ],
                  selected: {_showOriginal},
                  onSelectionChanged: (v) {
                    _showOriginal = v.first;
                    _loadPath();
                  },
                ),
                const SizedBox(height: 10),
                Container(
                  color: const Color(0xFF2A2A2A),
                  child: _path.isEmpty
                      ? const SizedBox(height: 120)
                      : InteractiveViewer(
                          maxScale: 5,
                          child: Image.file(
                            File(_path),
                            key: ValueKey('$_path$_stamp$_showOriginal'),
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Icon(Icons.broken_image_outlined, color: Colors.white54),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(context.t('Teks terdeteksi (${_regions.length})', 'Detected text (${_regions.length})'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    TextButton.icon(
                      onPressed: (_busy || _regions.isEmpty) ? null : _translateThis,
                      icon: const Icon(Icons.translate, size: 18),
                      label: Text(context.t('Terjemahkan gambar ini', 'Translate this image')),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final r in _regions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.t('Asli: ${r.original}', 'Original: ${r.original}'), style: TextStyle(fontSize: 12, color: muted)),
                        const SizedBox(height: 4),
                        TextField(
                          controller: r.controller,
                          decoration: InputDecoration(
                            isDense: true,
                            border: const OutlineInputBorder(),
                            hintText: context.t('Terjemahan (kosong = biarkan asli)', 'Translation (empty = keep the original)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _saveAndRender,
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check),
                  label: Text(context.t('Simpan dan gambar ulang', 'Save and redraw')),
                ),
                const SizedBox(height: 8),
                Text(
                  context.t(
                      'Latar teks lama diganti warna sekitarnya, lalu teks baru digambar di tempat yang sama. Hasil terbaik di gambar dengan latar polos.',
                      'The old text background is replaced with the surrounding color, then the new text is drawn in the same place. Works best on images with a plain background.'),
                  style: TextStyle(fontSize: 12, color: muted, height: 1.35),
                ),
              ],
            ),
    );
  }
}
