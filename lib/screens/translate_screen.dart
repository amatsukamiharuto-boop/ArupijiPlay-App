import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/translate_config.dart';
import '../models/game.dart';
import '../services/i18n.dart';
import '../services/settings_store.dart';
import '../services/studio_service.dart';
import '../services/translate_service.dart';
import 'image_editor_screen.dart';

Future<bool> _ask(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Batal', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Lanjut', 'Continue'))),
      ],
    ),
  );
  return r == true;
}

/// Pesan dari proses lama (ekstrak, terapkan, pindai) ditulis dalam bahasa Indonesia di sisi Android.
/// Di sini diterjemahkan ke Inggris kalau app diatur ke English.
String _localizeMsg(BuildContext context, String m) {
  if (context.read<SettingsStore>().appLang != 'en') return m;
  const rules = <List<String>>[
    [r'^Menyiapkan file game\.\.\.$', 'Preparing game files...'],
    [r'^Mendekripsi file: (\d+)$', r'Decrypting files: $1'],
    [r'^Membaca (.+) \((\d+)/(\d+)\)$', r'Reading $1 ($2/$3)'],
    [r'^Menulis (.+) \((\d+)/(\d+)\)$', r'Writing $1 ($2/$3)'],
    [r'^Membuat gambar (.+) \((\d+)/(\d+)\)$', r'Rendering image $1 ($2/$3)'],
    [r'^Selesai\. (\d+) teks ditemukan\.$', r'Done. $1 texts found.'],
    [r'^Selesai\. (\d+) teks ditemukan di (\d+) gambar\.$', r'Done. $1 texts found in $2 images.'],
    [r'^Selesai\. (\d+) file data ditulis\..*$', r'Done. $1 data files written. Reopen the game to see the result.'],
    [r'^Selesai\. (\d+) gambar diperbarui\.$', r'Done. $1 images updated.'],
    [r'^Semua file dikembalikan ke versi asli\.$', 'All files restored to the original version.'],
    [r'^Tidak ada gambar PNG di folder yang dipilih\.$', 'No PNG images in the selected folders.'],
    [r'^Dibatalkan\. (\d+) teks ditemukan\.$', r'Cancelled. $1 texts found.'],
    [r'^Mulai\.\.\.$', 'Starting...'],
  ];
  for (final r in rules) {
    final mt = RegExp(r[0]).firstMatch(m);
    if (mt != null) {
      return r[1].replaceAllMapped(RegExp(r'\$(\d)'), (g) => mt.group(int.parse(g.group(1)!)) ?? '');
    }
  }
  return m;
}

String _taskName(BuildContext context, String t) {
  if (context.read<SettingsStore>().appLang != 'en') return t;
  const names = {
    'Ekstrak teks': 'Extract text',
    'Terapkan teks': 'Apply text',
    'Pindai gambar': 'Scan images',
    'Kembalikan asli': 'Restore original',
    'Terapkan gambar': 'Apply images',
    'Terjemahkan': 'Translate',
  };
  return names[t] ?? t;
}

enum _Grp { names, system, database, maps, common, troops, other }

/// Terjemahan bertahap. Teks diekstrak gratis, lalu kamu memilih bagian mana yang dikirim ke AI.
class TranslateScreen extends StatefulWidget {
  const TranslateScreen({super.key, required this.game});
  final Game game;
  @override
  State<TranslateScreen> createState() => _TranslateScreenState();
}

class _TranslateScreenState extends State<TranslateScreen> {
  Timer? _timer;
  Map<String, dynamic> _st = {};
  List<Map<String, dynamic>> _files = [];
  final Set<String> _sel = {};
  bool _wasRunning = false;
  int _refresh = 0;

  bool get _running => _st['running'] == true;
  int _n(Map<String, dynamic> e, String k) => (e[k] as num?)?.toInt() ?? 0;
  int get _total => _files.fold(0, (a, e) => a + _n(e, 'count'));
  int get _done => _files.fold(0, (a, e) => a + _n(e, 'done'));
  bool get _extracted => _total > 0;
  Iterable<Map<String, dynamic>> get _selected => _files.where((e) => _sel.contains(e['file']));
  int get _selPend => _selected.fold(0, (a, e) => a + _n(e, 'pend'));
  int get _selChars => _selected.fold(0, (a, e) => a + _n(e, 'chars'));

  @override
  void initState() {
    super.initState();
    TranslateService.appLang = context.read<SettingsStore>().appLang;
    _loadFiles();
    _poll();
    _timer = Timer.periodic(const Duration(milliseconds: 800), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadFiles() async {
    try {
      final f = await TranslateService.fileStats(widget.game);
      if (!mounted) return;
      setState(() {
        _files = f;
        _sel.removeWhere((k) => !_files.any((e) => e['file'] == k && _n(e, 'pend') > 0));
      });
    } catch (_) {}
  }

  Future<void> _poll() async {
    try {
      final st = await StudioService.status();
      if (!mounted) return;
      final running = st['running'] == true;
      final finished = _wasRunning && !running;
      if (finished || running != _wasRunning || !mapEquals(_st, st)) {
        setState(() {
          _st = st;
          _wasRunning = running;
        });
      }
      if (finished) {
        await _loadFiles();
        if (!mounted) return;
        setState(() => _refresh++);
        final err = st['error'];
        _snack(err != null ? context.t('Gagal: $err', 'Failed: $err') : _localizeMsg(context, '${st['message']}'),
            error: err != null);
      }
    } catch (_) {}
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.red.shade700 : null,
      duration: Duration(seconds: error ? 8 : 4),
    ));
  }

  Future<void> _do(Future<void> Function() f) async {
    try {
      await f();
      await _poll();
    } on PlatformException catch (e) {
      if (!mounted) return;
      _snack(e.message ?? context.t('Gagal', 'Failed'), error: true);
    }
  }

  String _fmt(int chars) =>
      chars >= 1000 ? '${(chars / 1000).toStringAsFixed(1)} ${context.t('rb', 'k')}' : '$chars';

  // ------------------------------------------------------------------ pilihan

  _Grp _groupOf(String file) {
    if (file == '*') return _Grp.names;
    if (file == 'System.json') return _Grp.system;
    if (file == 'CommonEvents.json') return _Grp.common;
    if (file == 'Troops.json') return _Grp.troops;
    if (RegExp(r'^Map\d+\.json$').hasMatch(file)) return _Grp.maps;
    const db = {
      'Actors.json', 'Classes.json', 'Skills.json', 'Items.json', 'Weapons.json', 'Armors.json', 'Enemies.json', 'States.json'
    };
    if (db.contains(file)) return _Grp.database;
    return _Grp.other;
  }

  String _grpTitle(_Grp g) {
    switch (g) {
      case _Grp.names:
        return context.t('Nama karakter dan tempat', 'Character and place names');
      case _Grp.system:
        return context.t('Menu dan istilah sistem', 'Menus and system terms');
      case _Grp.database:
        return context.t('Item, skill, musuh, dan lainnya', 'Items, skills, enemies, and more');
      case _Grp.maps:
        return context.t('Dialog di peta', 'Map dialogue');
      case _Grp.common:
        return context.t('Event umum', 'Common events');
      case _Grp.troops:
        return context.t('Dialog saat battle', 'Battle dialogue');
      case _Grp.other:
        return context.t('Lainnya', 'Other');
    }
  }

  String _grpHint(_Grp g) {
    switch (g) {
      case _Grp.names:
        return context.t('Kecil dan murah. Terjemahkan dulu supaya nama konsisten di dialog.',
            'Small and cheap. Do it first so names stay consistent in dialogue.');
      case _Grp.system:
        return context.t('Teks menu, mata uang, dan pesan sistem (System.json).', 'Menu text, currency, and system messages (System.json).');
      case _Grp.database:
        return context.t('Nama dan deskripsi di database game.', 'Names and descriptions in the game database.');
      case _Grp.maps:
        return context.t('Cerita utama. Pilih peta satu per satu supaya hemat.', 'The main story. Pick maps one at a time to save quota.');
      case _Grp.common:
        return context.t('Dialog yang dipanggil dari banyak tempat.', 'Dialogue called from many places.');
      case _Grp.troops:
        return context.t('Dialog yang muncul di tengah pertarungan.', 'Dialogue that appears during battles.');
      case _Grp.other:
        return context.t('File data lain yang berisi teks.', 'Other data files that contain text.');
    }
  }

  String _fileLabel(Map<String, dynamic> e) {
    final file = e['file'] as String;
    if (file == '*') return context.t('Semua nama', 'All names');
    final label = (e['label'] as String?) ?? '';
    final base = file.replaceAll('.json', '');
    if (_groupOf(file) == _Grp.maps) return label.isEmpty ? base : '$base  ·  $label';
    final names = {
      'System.json': context.t('Menu dan sistem', 'Menus and system'),
      'CommonEvents.json': context.t('Event umum', 'Common events'),
      'Troops.json': context.t('Dialog battle', 'Battle dialogue'),
      'Actors.json': context.t('Aktor', 'Actors'),
      'Classes.json': context.t('Kelas', 'Classes'),
      'Skills.json': 'Skill',
      'Items.json': 'Item',
      'Weapons.json': context.t('Senjata', 'Weapons'),
      'Armors.json': 'Armor',
      'Enemies.json': context.t('Musuh', 'Enemies'),
      'States.json': 'State',
    };
    return names[file] ?? base;
  }

  void _toggle(String file, bool on) => setState(() {
        if (on) {
          _sel.add(file);
        } else {
          _sel.remove(file);
        }
      });

  Widget _group(_Grp g, List<Map<String, dynamic>> items) {
    final selectable = items.where((e) => _n(e, 'pend') > 0).toList();
    final allSel = selectable.isNotEmpty && selectable.every((e) => _sel.contains(e['file']));
    final someSel = selectable.any((e) => _sel.contains(e['file']));
    final pend = items.fold(0, (a, e) => a + _n(e, 'pend'));
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Checkbox(
          tristate: true,
          value: allSel ? true : (someSel ? null : false),
          onChanged: (selectable.isEmpty || _running)
              ? null
              : (_) => setState(() {
                    for (final e in selectable) {
                      if (allSel) {
                        _sel.remove(e['file']);
                      } else {
                        _sel.add(e['file'] as String);
                      }
                    }
                  }),
        ),
        title: Text(_grpTitle(g), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        subtitle: Text(
          '${_grpHint(g)}\n${context.t('$pend teks menunggu', '$pend texts waiting')}',
          style: const TextStyle(fontSize: 12, height: 1.3),
        ),
        children: [
          for (final e in items)
            CheckboxListTile(
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: _sel.contains(e['file']),
              onChanged: (_n(e, 'pend') > 0 && !_running) ? (v) => _toggle(e['file'] as String, v == true) : null,
              title: Text(_fileLabel(e), maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                _n(e, 'pend') == 0
                    ? context.t('${_n(e, 'count')} teks, semuanya sudah selesai', '${_n(e, 'count')} texts, all done')
                    : context.t('${_n(e, 'count')} teks, ${_n(e, 'done')} sudah, ${_n(e, 'pend')} menunggu',
                        '${_n(e, 'count')} texts, ${_n(e, 'done')} done, ${_n(e, 'pend')} waiting'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _groups() {
    final byGroup = <_Grp, List<Map<String, dynamic>>>{};
    for (final e in _files) {
      if (_n(e, 'count') == 0) continue;
      byGroup.putIfAbsent(_groupOf(e['file'] as String), () => []).add(e);
    }
    return [
      for (final g in _Grp.values)
        if (byGroup[g] != null) _group(g, byGroup[g]!),
    ];
  }

  // -------------------------------------------------------------- tindakan

  Future<void> _startTranslate({bool force = false}) async {
    final s = context.read<SettingsStore>();
    if (!TranslateConfig.ready) {
      _snack(context.t('Layanan terjemahan belum diaktifkan di versi app ini.', 'The translation service is not enabled in this app version.'),
          error: true);
      return;
    }
    if (_sel.isEmpty) {
      _snack(context.t('Pilih dulu bagian yang mau diterjemahkan.', 'Pick the parts you want to translate first.'));
      return;
    }
    final ok = force
        ? await _ask(
            context,
            context.t('Terjemahkan ulang bagian yang dipilih?', 'Retranslate the selected parts?'),
            context.t('Teks yang belum kamu edit sendiri akan dikirim ke AI lagi dan memakai kuota lagi. Teks yang sudah kamu edit tidak disentuh.',
                'Texts you have not edited yourself will be sent to the AI again and use quota again. Texts you edited are left alone.'))
        : await _ask(
            context,
            context.t('Terjemahkan bagian yang dipilih?', 'Translate the selected parts?'),
            context.t(
                'Sekitar $_selPend teks (kira-kira ${_fmt(_selChars)} karakter) akan dikirim ke layanan AI dan memakai kuota. Teks yang sudah diterjemahkan atau sudah kamu edit tidak dikirim lagi.',
                'About $_selPend texts (roughly ${_fmt(_selChars)} characters) will be sent to the AI service and use quota. Texts that are already translated or that you edited are not sent again.'));
    if (!ok || !mounted) return;
    await _do(() => TranslateService.translateText(widget.game, s, files: _sel.toList(), force: force));
  }

  Future<void> _menu(String v) async {
    if (v == 'force') {
      await _startTranslate(force: true);
    } else if (v == 'cancel') {
      await StudioService.cancel();
    }
  }

  void _showGuide() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('Cara menerjemahkan yang benar', 'How to translate the right way')),
        content: SingleChildScrollView(child: Text(_guideText(ctx), style: const TextStyle(height: 1.45))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t('Mengerti', 'Got it')))],
      ),
    );
  }

  String _guideText(BuildContext c) => c.t(
      '1. Ekstrak teks dulu. Gratis, tanpa internet, tidak memakai kuota.\n\n'
          '2. Pilih bagian yang mau diterjemahkan, jangan semuanya sekaligus. Mulai dari Nama dan Menu dan sistem karena kecil, lalu dialog peta satu per satu.\n\n'
          '3. Yang diterjemahkan hanya file di folder data: peta, event umum, battle, item, skill, nama, dan sistem. Folder audio, js, dan gambar karakter tidak disentuh. Teks yang ditulis di dalam plugin tidak ikut.\n\n'
          '4. Cek hasilnya di tab Edit teks dan perbaiki yang kurang pas. Teks yang sudah kamu edit tidak akan ditimpa lagi.\n\n'
          '5. Tulisan di gambar (judul, menu) ada di tab Gambar: pindai, terjemahkan, edit, lalu terapkan.\n\n'
          '6. Kalau sudah puas, tekan Terapkan teks. File asli selalu dicadangkan dan bisa dikembalikan lewat Kembalikan asli.',
      '1. Extract the text first. It is free, needs no internet, and uses no quota.\n\n'
          '2. Pick the parts to translate instead of everything at once. Start with Names and Menus and system because they are small, then map dialogue one map at a time.\n\n'
          '3. Only files in the data folder are translated: maps, common events, battles, items, skills, names, and system. The audio, js, and character image folders are not touched. Text written inside plugins is not included.\n\n'
          '4. Check the result in the Edit text tab and fix whatever sounds off. Texts you edited are never overwritten again.\n\n'
          '5. Text inside images (titles, menus) is in the Images tab: scan, translate, edit, then apply.\n\n'
          '6. When you are happy, tap Apply text. The original files are always backed up and can be restored with Restore original.');

  void _studioSettings(SettingsStore s) {
    final plain = TextEditingController(text: '${s.wrapPlain}');
    final face = TextEditingController(text: '${s.wrapFace}');
    var script = s.ocrScript;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(ctx.t('Pengaturan hasil terjemahan', 'Translation output settings')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ctx.t('Bahasa tulisan di gambar game', 'Language of the text in game images')),
                DropdownButton<String>(
                  value: script,
                  isExpanded: true,
                  items: [
                    DropdownMenuItem(value: 'latin', child: Text(ctx.t('Latin (Inggris dan sejenisnya)', 'Latin (English and similar)'))),
                    DropdownMenuItem(value: 'japanese', child: Text(ctx.t('Jepang', 'Japanese'))),
                    DropdownMenuItem(value: 'chinese', child: Text(ctx.t('Mandarin', 'Chinese'))),
                    DropdownMenuItem(value: 'korean', child: Text(ctx.t('Korea', 'Korean'))),
                  ],
                  onChanged: (v) => setD(() => script = v ?? 'latin'),
                ),
                const SizedBox(height: 12),
                Text(ctx.t('Panjang baris dialog (jumlah huruf). Baris yang lebih panjang dipotong otomatis.',
                    'Dialogue line length (characters). Longer lines are wrapped automatically.')),
                const SizedBox(height: 8),
                TextField(
                  controller: plain,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: ctx.t('Tanpa gambar wajah', 'Without face image'), border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: face,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: ctx.t('Dengan gambar wajah', 'With face image'), border: const OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t('Batal', 'Cancel'))),
            FilledButton(
              onPressed: () async {
                await s.setOcrScript(script);
                await s.setWrap(int.tryParse(plain.text) ?? 46, int.tryParse(face.text) ?? 38);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(ctx.t('Simpan', 'Save')),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ tampilan

  Widget _statusCard() {
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(160);
    final tot = (_st['total'] as num?)?.toInt() ?? 0;
    final dn = (_st['done'] as num?)?.toInt() ?? 0;
    final msg = (_st['message'] as String?) ?? '';
    final err = _st['error'] as String?;
    if (!_running && msg.isEmpty && err == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_running) ...[
            LinearProgressIndicator(value: tot > 0 ? dn / tot : null),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text('${_taskName(context, '${_st['task']}')}: ${_localizeMsg(context, msg)}',
                      style: TextStyle(fontSize: 12, color: muted)),
                ),
                TextButton(onPressed: StudioService.cancel, child: Text(context.t('Batal', 'Cancel'))),
              ],
            ),
          ] else if (err != null)
            Text(context.t('Gagal: $err', 'Failed: $err'),
                style: TextStyle(fontSize: 12, color: Colors.red.shade400, fontWeight: FontWeight.w600))
          else
            Text(_localizeMsg(context, msg), style: TextStyle(fontSize: 12, color: muted)),
        ],
      ),
    );
  }

  Widget _stepCard(int n, String title, String sub, List<Widget> body) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: scheme.primary,
                  child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
              ],
            ),
            const SizedBox(height: 6),
            Text(sub, style: TextStyle(fontSize: 12.5, height: 1.4, color: scheme.onSurface.withAlpha(170))),
            const SizedBox(height: 10),
            ...body,
          ],
        ),
      ),
    );
  }

  Widget _translateTab(SettingsStore s) {
    final g = widget.game;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
      children: [
        if (!TranslateConfig.ready)
          Card(
            color: Colors.orange.withAlpha(40),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(context.t(
                  'Layanan terjemahan belum diaktifkan di versi app ini. Ekstrak dan edit teks tetap bisa dipakai.',
                  'The translation service is not enabled in this app version. Extracting and editing text still work.')),
            ),
          ),
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ExpansionTile(
            initiallyExpanded: !_extracted,
            shape: const Border(),
            collapsedShape: const Border(),
            leading: const Icon(Icons.lightbulb_outline),
            title: Text(context.t('Cara menerjemahkan yang benar', 'How to translate the right way'),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(_guideText(context), style: const TextStyle(height: 1.45, fontSize: 13))],
          ),
        ),
        _stepCard(
          1,
          context.t('Ekstrak teks', 'Extract text'),
          context.t('Gratis, tanpa internet, tidak memakai kuota. Membaca semua teks dari folder data game.',
              'Free, no internet, no quota. Reads all the text from the game\'s data folder.'),
          [
            Text(
              _extracted
                  ? context.t('$_total teks ditemukan, $_done sudah diterjemahkan.', '$_total texts found, $_done already translated.')
                  : context.t('Belum ada teks.', 'No text yet.'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: _running ? null : () => _do(() => StudioService.startExtract(g)),
              child: Text(_extracted ? context.t('Ekstrak ulang', 'Extract again') : context.t('Ekstrak teks', 'Extract text')),
            ),
          ],
        ),
        _stepCard(
          2,
          context.t('Pilih bagian, lalu terjemahkan', 'Pick parts, then translate'),
          context.t('Hanya yang kamu centang yang dikirim ke AI, jadi kuota hemat. Mulai dari yang kecil.',
              'Only what you tick is sent to the AI, so quota is saved. Start with the small ones.'),
          [
            if (!_extracted)
              Text(context.t('Ekstrak teks dulu di langkah 1.', 'Extract the text first in step 1.'))
            else ...[
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: Text(context.t('Nama + menu dulu', 'Names + menus first')),
                    onPressed: _running
                        ? null
                        : () => setState(() {
                              for (final e in _files) {
                                final f = e['file'] as String;
                                if ((f == '*' || f == 'System.json') && _n(e, 'pend') > 0) _sel.add(f);
                              }
                            }),
                  ),
                  ActionChip(
                    label: Text(context.t('Kosongkan pilihan', 'Clear selection')),
                    onPressed: _running ? null : () => setState(_sel.clear),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ..._groups(),
              const SizedBox(height: 4),
              Text(
                _sel.isEmpty
                    ? context.t('Belum ada yang dipilih.', 'Nothing picked yet.')
                    : context.t('Dipilih: ${_sel.length} bagian, sekitar $_selPend teks (${_fmt(_selChars)} karakter).',
                        'Picked: ${_sel.length} parts, about $_selPend texts (${_fmt(_selChars)} characters).'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: (_running || _sel.isEmpty || _selPend == 0) ? null : _startTranslate,
                icon: const Icon(Icons.translate, size: 18),
                label: Text(context.t('Terjemahkan yang dipilih', 'Translate the selected')),
              ),
            ],
          ],
        ),
        _stepCard(
          3,
          context.t('Terapkan ke game', 'Apply to the game'),
          context.t('Menulis terjemahan ke file data game. Teks yang belum diterjemahkan tetap berbahasa asli. Tulisan di gambar diterapkan terpisah di tab Gambar.',
              'Writes the translation into the game\'s data files. Texts you have not translated stay in the original language. Text in images is applied separately in the Images tab.'),
          [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: (_running || _done == 0)
                      ? null
                      : () async {
                          final ok = await _ask(
                              context,
                              context.t('Terapkan ke game?', 'Apply to the game?'),
                              context.t('File data game akan ditulis ulang dengan terjemahan. File asli tetap aman dan bisa dikembalikan kapan saja.',
                                  'The game data files will be rewritten with the translation. The originals stay safe and can be restored any time.'));
                          if (!ok || !mounted) return;
                          await _do(() => StudioService.startApplyText(g, s));
                        },
                  child: Text(context.t('Terapkan teks', 'Apply text')),
                ),
                OutlinedButton(
                  onPressed: _running
                      ? null
                      : () async {
                          final ok = await _ask(
                              context,
                              context.t('Kembalikan ke asli?', 'Restore the original?'),
                              context.t('Teks dan gambar game dikembalikan ke versi sebelum diterjemahkan. Hasil terjemahanmu di sini tetap tersimpan.',
                                  'The game text and images go back to the version before translating. Your translations here stay saved.'));
                          if (!ok || !mounted) return;
                          await _do(() => StudioService.startRevert(g));
                        },
                  child: Text(context.t('Kembalikan asli', 'Restore original')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsStore>();
    TranslateService.appLang = s.appLang;
    final g = widget.game;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(tooltip: context.t('Panduan', 'Guide'), icon: const Icon(Icons.help_outline), onPressed: _showGuide),
            IconButton(
              tooltip: context.t('Pengaturan hasil terjemahan', 'Translation output settings'),
              icon: const Icon(Icons.tune),
              onPressed: () => _studioSettings(s),
            ),
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => [
                PopupMenuItem(value: 'force', child: Text(context.t('Terjemahkan ulang yang dipilih', 'Retranslate selected'))),
                PopupMenuItem(value: 'cancel', child: Text(context.t('Batalkan proses', 'Cancel process'))),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            _statusCard(),
            TabBar(tabs: [
              Tab(text: context.t('Terjemahkan', 'Translate')),
              Tab(text: context.t('Edit teks', 'Edit text')),
              Tab(text: context.t('Gambar', 'Images')),
            ]),
            Expanded(
              child: TabBarView(
                children: [
                  _translateTab(s),
                  _EditTab(key: ValueKey('e$_refresh'), game: g),
                  _ImagesTab(key: ValueKey('i$_refresh'), game: g, running: _running, onAction: _do),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ edit teks

class _EditTab extends StatefulWidget {
  const _EditTab({super.key, required this.game});
  final Game game;
  @override
  State<_EditTab> createState() => _EditTabState();
}

class _EditTabState extends State<_EditTab> {
  static const _cats = <String, List<String>>{
    'dialog': ['dialog', 'scroll'],
    'name': ['name'],
    'other': ['choice', 'db', 'system', 'map', 'misc'],
  };

  final _items = <Map<String, dynamic>>[];
  final _scroll = ScrollController();
  Timer? _deb;
  String _cat = 'dialog';
  String _q = '';
  bool _onlyDone = false;
  bool _loading = false;
  bool _end = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _more();
    });
    _more();
  }

  @override
  void dispose() {
    _deb?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _more() async {
    if (_loading || _end) return;
    _loading = true;
    final gen = _gen;
    var failed = false;
    List<Map<String, dynamic>> r = const [];
    try {
      r = await TranslateService.list(widget.game.id, _cats[_cat]!, _q, _items.length, 40, onlyDone: _onlyDone);
    } catch (_) {
      failed = true;
    }
    if (gen != _gen) return; // filter berubah selama menunggu
    _loading = false;
    if (failed) {
      _end = true;
    } else {
      _items.addAll(r);
      if (r.length < 40) _end = true;
    }
    if (mounted) setState(() {});
  }

  void _reset() {
    setState(() {
      _gen++;
      _items.clear();
      _end = false;
      _loading = false;
    });
    _more();
  }

  void _onSearch(String v) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 400), () {
      _q = v;
      _reset();
    });
  }

  String _short(String f) => f == '*' ? '' : f.replaceAll('.json', '');

  Future<void> _edit(Map<String, dynamic> item) async {
    final c = TextEditingController(text: (item['translated'] as String?) ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('Edit terjemahan', 'Edit translation')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ctx.t('Teks asli', 'Original text'),
                  style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.onSurface.withAlpha(150))),
              const SizedBox(height: 4),
              SelectableText(item['original'] as String),
              const SizedBox(height: 14),
              TextField(
                controller: c,
                minLines: 3,
                maxLines: 10,
                autofocus: true,
                decoration: InputDecoration(labelText: ctx.t('Terjemahan', 'Translation'), border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 6),
              Text(
                ctx.t('Jangan hapus kode seperti \\C[2], \\N[1], atau {0}. Tekan enter untuk pindah baris. Kosongkan untuk memakai teks asli.',
                    'Do not remove codes like \\C[2], \\N[1], or {0}. Press enter for a new line. Leave it empty to keep the original text.'),
                style: TextStyle(fontSize: 11, color: Theme.of(ctx).colorScheme.onSurface.withAlpha(140)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Batal', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Simpan', 'Save'))),
        ],
      ),
    );
    if (ok == true) {
      await StudioService.update((item['id'] as num).toInt(), c.text);
      if (!mounted) return;
      setState(() {
        item['translated'] = c.text;
        item['edited'] = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withAlpha(150);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(
            spacing: 8,
            children: [
              for (final e in {
                'dialog': context.t('Dialog', 'Dialogue'),
                'name': context.t('Nama', 'Names'),
                'other': context.t('Menu dan lainnya', 'Menus and more'),
              }.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _cat == e.key,
                  onSelected: (_) {
                    _cat = e.key;
                    _reset();
                  },
                ),
              FilterChip(
                label: Text(context.t('Sudah diterjemahkan', 'Translated only')),
                selected: _onlyDone,
                onSelected: (v) {
                  _onlyDone = v;
                  _reset();
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            onChanged: _onSearch,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: context.t('Cari teks asli atau terjemahan', 'Search original or translated text'),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: _items.isEmpty && !_loading
              ? Center(child: Text(context.t('Belum ada data.', 'No data yet.'), style: TextStyle(color: muted)))
              : ListView.separated(
                  controller: _scroll,
                  itemCount: _items.length + (_end ? 0 : 1),
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    if (i >= _items.length) {
                      return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                    }
                    final it = _items[i];
                    final tr = (it['translated'] as String?) ?? '';
                    final orig = (it['original'] as String?) ?? '';
                    final where = _short('${it['file']}');
                    return ListTile(
                      onTap: () => _edit(it),
                      title: Text(
                        where.isEmpty ? orig : '$where: $orig',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      subtitle: Text(
                        tr.isEmpty ? context.t('(belum diterjemahkan)', '(not translated yet)') : tr,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: tr.isEmpty ? muted : theme.colorScheme.onSurface),
                      ),
                      trailing: it['edited'] == true ? Icon(Icons.edit, size: 16, color: theme.colorScheme.primary) : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ tab gambar

class _ImagesTab extends StatefulWidget {
  const _ImagesTab({super.key, required this.game, required this.running, required this.onAction});
  final Game game;
  final bool running;
  final Future<void> Function(Future<void> Function()) onAction;
  @override
  State<_ImagesTab> createState() => _ImagesTabState();
}

class _ImagesTabState extends State<_ImagesTab> {
  List<Map<String, dynamic>> _files = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final f = await StudioService.imageFiles(widget.game.id);
      if (mounted) setState(() => _files = f);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  int get _waiting => _files.fold(0, (a, f) => a + (((f['count'] as num?)?.toInt() ?? 0) - ((f['done'] as num?)?.toInt() ?? 0)));

  Future<void> _scan() async {
    final s = context.read<SettingsStore>();
    final folders = <List<String>>[
      ['titles1', 'Layar judul (titles1)', 'Title screen (titles1)', 'Paling sering ada tulisan.', 'Most likely to have text.'],
      ['titles2', 'Hiasan layar judul (titles2)', 'Title decoration (titles2)', 'Kadang berisi logo.', 'Sometimes holds the logo.'],
      ['pictures', 'Gambar umum (pictures)', 'General pictures (pictures)', 'Gambar cerita, poster, dan tombol.', 'Story images, posters, and buttons.'],
      ['system', 'Sistem (system)', 'System (system)', 'Jarang perlu. Dipilih kalau menu berupa gambar.', 'Rarely needed. Pick it if menus are images.'],
      ['enemies', 'Musuh (enemies)', 'Enemies (enemies)', 'Jarang ada tulisan.', 'Rarely has text.'],
    ];
    final chosen = <String>{'titles1', 'titles2', 'pictures'};
    var script = s.ocrScript;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(ctx.t('Pindai tulisan di gambar', 'Scan text in images')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ctx.t('Pilih folder gambar. Makin banyak, makin lama prosesnya.', 'Pick the image folders. The more you pick, the longer it takes.')),
                for (final f in folders)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(ctx.t(f[1], f[2])),
                    subtitle: Text(ctx.t(f[3], f[4]), style: const TextStyle(fontSize: 11.5)),
                    value: chosen.contains(f[0]),
                    onChanged: (v) => setD(() {
                      if (v == true) {
                        chosen.add(f[0]);
                      } else {
                        chosen.remove(f[0]);
                      }
                    }),
                  ),
                const SizedBox(height: 8),
                Text(ctx.t('Bahasa tulisan di gambar', 'Language of the text in the images')),
                DropdownButton<String>(
                  value: script,
                  isExpanded: true,
                  items: [
                    DropdownMenuItem(value: 'latin', child: Text(ctx.t('Latin (Inggris dan sejenisnya)', 'Latin (English and similar)'))),
                    DropdownMenuItem(value: 'japanese', child: Text(ctx.t('Jepang', 'Japanese'))),
                    DropdownMenuItem(value: 'chinese', child: Text(ctx.t('Mandarin', 'Chinese'))),
                    DropdownMenuItem(value: 'korean', child: Text(ctx.t('Korea', 'Korean'))),
                  ],
                  onChanged: (v) => setD(() => script = v ?? 'latin'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Batal', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Pindai', 'Scan'))),
          ],
        ),
      ),
    );
    if (go != true || chosen.isEmpty) return;
    await s.setOcrScript(script);
    await widget.onAction(() => StudioService.startScan(widget.game, s, chosen.toList()));
  }

  Future<void> _translateAll() async {
    final s = context.read<SettingsStore>();
    if (!TranslateConfig.ready) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.t('Layanan terjemahan belum diaktifkan di versi app ini.', 'The translation service is not enabled in this app version.'))));
      return;
    }
    final ok = await _ask(
        context,
        context.t('Terjemahkan semua tulisan gambar?', 'Translate all image text?'),
        context.t('Sekitar $_waiting teks gambar akan dikirim ke layanan AI dan memakai kuota. Kalau mau lebih hemat, buka satu gambar lalu terjemahkan gambar itu saja.',
            'About $_waiting image texts will be sent to the AI service and use quota. To save more, open a single image and translate only that one.'));
    if (!ok || !mounted) return;
    await widget.onAction(() => TranslateService.translateImages(widget.game, s));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<SettingsStore>();
    final g = widget.game;
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(150);
    if (_loading) return const Center(child: CircularProgressIndicator());

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: widget.running ? null : _scan,
                icon: const Icon(Icons.document_scanner_outlined, size: 18),
                label: Text(context.t('1. Pindai gambar', '1. Scan images')),
              ),
              FilledButton.tonalIcon(
                onPressed: (widget.running || _files.isEmpty || _waiting == 0) ? null : _translateAll,
                icon: const Icon(Icons.translate, size: 18),
                label: Text(context.t('2. Terjemahkan semua', '2. Translate all')),
              ),
              FilledButton.icon(
                onPressed: (widget.running || _files.isEmpty) ? null : () => widget.onAction(() => StudioService.startApplyImages(g)),
                icon: const Icon(Icons.image_outlined, size: 18),
                label: Text(context.t('3. Terapkan gambar', '3. Apply images')),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          child: Text(
            context.t(
                'Tulisan di dalam gambar (misalnya judul dan menu utama) dibaca dari gambar, diterjemahkan, lalu digambar ulang. Buka satu gambar untuk memeriksa dan mengedit teksnya. Dari sana kamu juga bisa menerjemahkan gambar itu saja supaya hemat kuota.',
                'Text inside images (such as titles and the main menu) is read from the image, translated, then redrawn. Open one image to check and edit its text. From there you can also translate just that image to save quota.'),
            style: TextStyle(fontSize: 12, color: muted, height: 1.35),
          ),
        ),
        Expanded(
          child: _files.isEmpty
              ? Center(child: Text(context.t('Belum ada gambar yang dipindai.', 'No images scanned yet.'), style: TextStyle(color: muted)))
              : ListView.separated(
                  itemCount: _files.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final f = _files[i];
                    final rel = f['file'] as String;
                    return ListTile(
                      leading: SizedBox(
                        width: 56,
                        height: 56,
                        child: Image.file(
                          File('${g.path}/$rel'),
                          fit: BoxFit.cover,
                          cacheWidth: 112,
                          errorBuilder: (_, __, ___) => const Icon(Icons.image_not_supported_outlined),
                        ),
                      ),
                      title: Text(rel.split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(context.t('${f['count']} teks, ${f['done']} diterjemahkan', '${f['count']} texts, ${f['done']} translated')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => ImageEditorScreen(game: g, file: rel)),
                        );
                        _load();
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
