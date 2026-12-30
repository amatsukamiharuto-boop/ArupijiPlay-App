import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_info.dart';
import '../config/features.dart';
import '../config/translate_config.dart';
import '../services/i18n.dart';
import '../services/native_bridge.dart';
import '../services/settings_store.dart';
import 'about_screen.dart';
import 'debug_screen.dart';
import 'onboarding_screen.dart';
import 'splash_screen.dart';
import 'support_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Bagian API AI disembunyikan (lihat Features.showAiConfig), controller tetap disiapkan.
  late final TextEditingController _url;
  late final TextEditingController _key;
  late final TextEditingController _model;
  late final TextEditingController _glossary;
  bool _hideKey = true;

  static const _langs = ['Indonesian', 'English', 'Malay', 'Japanese', 'Korean', 'Chinese (Simplified)', 'Spanish', 'Portuguese'];
  static const _langNames = <String, List<String>>{
    'Indonesian': ['Indonesia', 'Indonesian'],
    'English': ['Inggris', 'English'],
    'Malay': ['Melayu', 'Malay'],
    'Japanese': ['Jepang', 'Japanese'],
    'Korean': ['Korea', 'Korean'],
    'Chinese (Simplified)': ['Mandarin (Sederhana)', 'Chinese (Simplified)'],
    'Spanish': ['Spanyol', 'Spanish'],
    'Portuguese': ['Portugis', 'Portuguese'],
  };
  static const _presets = {
    'OpenAI': ['https://api.openai.com/v1', 'gpt-4o-mini'],
    'Gemini': ['https://generativelanguage.googleapis.com/v1beta/openai', 'gemini-2.0-flash'],
    'OpenRouter': ['https://openrouter.ai/api/v1', 'openai/gpt-4o-mini'],
    'Groq': ['https://api.groq.com/openai/v1', 'llama-3.3-70b-versatile'],
  };

  @override
  void initState() {
    super.initState();
    final s = context.read<SettingsStore>();
    _url = TextEditingController(text: s.baseUrl);
    _key = TextEditingController(text: s.apiKey);
    _model = TextEditingController(text: s.model);
    _glossary = TextEditingController(text: s.glossary);
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    _model.dispose();
    _glossary.dispose();
    super.dispose();
  }

  Future<void> _saveAi() async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = context.t('Pengaturan tersimpan', 'Settings saved');
    await context.read<SettingsStore>().saveAi(
          baseUrl: _url.text,
          apiKey: _key.text,
          model: _model.text,
          glossary: _glossary.text,
        );
    messenger.showSnackBar(SnackBar(content: Text(saved)));
  }

  Future<void> _openReport() async {
    final messenger = ScaffoldMessenger.of(context);
    final fail = context.t('Tidak bisa membuka browser. Buka manual: ${AppInfo.reportUrl}', 'Could not open the browser. Open it manually: ${AppInfo.reportUrl}');
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(AppInfo.reportUrl), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(fail), duration: const Duration(seconds: 6)));
  }

  // ------------------------------------------------------------ komponen

  Widget _card(String title, IconData icon, List<Widget> children) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.onSurface.withAlpha(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 16, color: scheme.primary),
            const SizedBox(width: 8),
            Text(title.toUpperCase(),
                style: TextStyle(fontSize: 11.5, letterSpacing: 1, fontWeight: FontWeight.w700, color: scheme.onSurface.withAlpha(150))),
          ]),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 4),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
      );

  Widget _segments(String value, Map<String, String> options, void Function(String) onChanged) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [for (final e in options.entries) ButtonSegment(value: e.key, label: Text(e.value))],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      ),
    );
  }

  Widget _hint(String text) {
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(150);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Text(text, style: TextStyle(fontSize: 12, color: muted, height: 1.35)),
    );
  }

  Widget _toggle(String title, String sub, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
      subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _link(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, size: 21),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
  }

  /// Pratinjau kecil susunan tombol di game: ikut berubah saat transparansi dan ukuran digeser.
  Widget _preview(SettingsStore s) {
    final k = s.btnScale;
    Widget round(String t, double size) => Container(
          width: size * k,
          height: size * k,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white24, border: Border.all(color: Colors.white38)),
          child: Text(t, style: TextStyle(color: Colors.white, fontSize: 11 * k, fontWeight: FontWeight.w700)),
        );
    Widget arm(IconData i) => Container(
          width: 20 * k,
          height: 20 * k,
          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
          child: Icon(i, size: 17 * k, color: Colors.white70),
        );
    return Container(
      height: 118,
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 6),
      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(14)),
      child: Opacity(
        opacity: s.opacity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  arm(Icons.arrow_drop_up),
                  Row(mainAxisSize: MainAxisSize.min, children: [arm(Icons.arrow_left), SizedBox(width: 20 * k, height: 20 * k), arm(Icons.arrow_right)]),
                  arm(Icons.arrow_drop_down),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [round('X', 30), const SizedBox(width: 8), round('Z', 36)],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _perfHint(String mode) {
    if (mode == 'full') {
      return context.t('Tanpa pembatasan. Cocok untuk HP RAM 6 GB ke atas.', 'No limits. Best for phones with 6 GB of RAM or more.');
    }
    if (mode == 'saver') {
      return context.t(
          'Game dibatasi 30 FPS dan cache gambar dikecilkan. Jauh lebih ringan dan tidak panas, cocok untuk HP RAM 2-3 GB atau kalau game terasa berat. Kecepatan permainan tetap normal.',
          'The game is capped at 30 FPS and the image cache is made smaller. Much lighter and cooler, good for phones with 2-3 GB of RAM or when a game feels heavy. Game speed stays normal.');
    }
    return context.t(
        'Menyesuaikan RAM HP: RAM sekitar 3 GB ke bawah memakai mode Hemat, sekitar 4 GB memakai cache gambar yang lebih kecil, selebihnya penuh.',
        'Adapts to the phone\'s RAM: about 3 GB or less uses Saver, about 4 GB uses a smaller image cache, anything above runs at full performance.');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    final custom = s.controlMode == 'custom';

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Icon(Icons.settings_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Text(context.t('Pengaturan', 'Settings')),
        ]),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _card(context.t('Tampilan dan bahasa', 'Appearance and language'), Icons.palette_outlined, [
            _label(context.t('Tema', 'Theme')),
            _segments(s.themeMode, {'system': context.t('Auto', 'Auto'), 'light': context.t('Terang', 'Light'), 'dark': context.t('Gelap', 'Dark')}, s.setThemeMode),
            const SizedBox(height: 10),
            _label(context.t('Bahasa app', 'App language')),
            _segments(s.appLang, {'id': 'Indonesia', 'en': 'English'}, s.setAppLang),
            _hint(context.t('Hanya mengubah tampilan app, bukan bahasa game.', 'Only changes the app interface, not the game\'s language.')),
          ]),
          _card(context.t('Kontrol dan gameplay', 'Controls and gameplay'), Icons.gamepad_outlined, [
            _label(context.t('Mode tombol', 'Button mode')),
            _segments(s.controlMode, {'fixed': context.t('Tetap', 'Fixed'), 'custom': context.t('Atur sendiri', 'Editable')}, s.setControlMode),
            _hint(custom
                ? context.t('Posisi dan ukuran tiap tombol diatur dari menu garis tiga di dalam game (Atur posisi dan ukuran tombol).',
                    'Each button\'s position and size is edited from the three-line menu inside the game (Edit button position and size).')
                : context.t('Tombol selalu di posisi standar dan tidak ada menu edit. Paling simpel, langsung main.',
                    'Buttons always stay in the standard position and there is no edit menu. Simplest, just play.')),
            _preview(s),
            Text('${context.t('Transparansi', 'Opacity')}: ${(s.opacity * 100).round()}%'),
            Slider(value: s.opacity, min: 0.15, max: 1, divisions: 17, onChanged: s.setOpacity),
            Text('${context.t('Ukuran tombol', 'Button size')}: ${(s.btnScale * 100).round()}%'),
            Slider(value: s.btnScale, min: 0.7, max: 1.6, divisions: 9, onChanged: s.setBtnScale),
            if (custom)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: Text(context.t('Kembalikan posisi tombol', 'Reset button positions')),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final msg = context.t('Posisi tombol dikembalikan ke bawaan saat game dibuka berikutnya.',
                        'Button positions will go back to default the next time a game opens.');
                    await s.setResetControls(true);
                    messenger.showSnackBar(SnackBar(content: Text(msg)));
                  },
                ),
              ),
            const Divider(height: 22),
            _toggle(
                context.t('Mode gamepad', 'Gamepad mode'),
                context.t('Tombol layar di game RPG Maker. Di game HTML disembunyikan dulu.', 'On-screen buttons in RPG Maker games. Hidden at first in HTML games.'),
                s.gamepad,
                s.setGamepad),
            _toggle(
                context.t('Mode kursor', 'Cursor mode'),
                context.t('Layar jadi touchpad: geser untuk menggerakkan kursor, ketuk untuk klik.', 'The screen becomes a touchpad: drag to move the cursor, tap to click.'),
                s.cursorMode,
                s.setCursorMode),
            if (s.cursorMode) ...[
              Text('${context.t('Kecepatan kursor', 'Cursor speed')}: ${s.cursorSpeed.toStringAsFixed(1)}x'),
              Slider(value: s.cursorSpeed, min: 0.6, max: 4, divisions: 34, onChanged: s.setCursorSpeed),
            ],
            _toggle(
                context.t('Menu Cheat', 'Cheat menu'),
                context.t('Menu Cheat (mirip MTools) di dalam game. Kalau mati, semua cheat berhenti.', 'The MTools-style Cheat menu in the game. When off, all cheats stop.'),
                s.cheat,
                s.setCheat),
            _toggle(context.t('Tampilkan FPS', 'Show FPS'), context.t('Frame per detik di pojok kanan atas game.', 'Frames per second at the top right of the game.'), s.fps, s.setFps),
          ]),
          _card(context.t('Performa dan izin', 'Performance and permission'), Icons.speed, [
            _label(context.t('Mode performa', 'Performance mode')),
            _segments(s.perfMode, {'auto': context.t('Auto', 'Auto'), 'full': context.t('Penuh', 'Full'), 'saver': context.t('Hemat', 'Saver')}, s.setPerfMode),
            _hint(_perfHint(s.perfMode)),
            const Divider(height: 22),
            const _StoragePermissionTile(),
          ]),
          _card(context.t('Terjemahan', 'Translation'), Icons.translate, [
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(context.t('Bahasa tujuan', 'Target language')),
              trailing: DropdownButton<String>(
                value: _langs.contains(s.targetLang) ? s.targetLang : _langs.first,
                items: [for (final l in _langs) DropdownMenuItem(value: l, child: Text(context.t(_langNames[l]![0], _langNames[l]![1])))],
                onChanged: (v) {
                  if (v != null) s.setLang(v);
                },
              ),
            ),
            _hint(TranslateConfig.ready
                ? context.t('Buka tab Terjemahan untuk memilih game dan bagian yang mau diterjemahkan.', 'Open the Translation tab to pick a game and the parts to translate.')
                : context.t('Layanan terjemahan belum diaktifkan di versi app ini. Ekstrak dan edit teks tetap bisa dipakai.',
                    'The translation service is not enabled in this app version. Extracting and editing text still work.')),
          ]),
          _card(context.t('Lainnya', 'More'), Icons.more_horiz, [
            _link(Icons.menu_book_outlined, context.t('Panduan', 'Guide'),
                () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OnboardingScreen(replay: true)))),
            _link(Icons.play_circle_outline, context.t('Putar ulang animasi pembuka', 'Replay opening animation'),
                () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SplashScreen(replay: true)))),
            _link(Icons.info_outline, context.t('Tentang', 'About'),
                () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AboutScreen()))),
            _link(Icons.favorite_border, context.t('Dukung developer', 'Support the developer'),
                () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SupportScreen()))),
            _link(Icons.bug_report_outlined, context.t('Lapor Bug / Error', 'Report a Bug / Error'), _openReport),
          ]),
          if (Features.showAiConfig) ..._translationSection(s, Theme.of(context).colorScheme.onSurface.withAlpha(140)),
          if (Features.showDebug) ..._debugSection(s),
        ],
      ),
    );
  }

  List<Widget> _translationSection(SettingsStore s, Color muted) => [
        const Divider(height: 32),
        const Text('Terjemahan AI', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          'Pengaturan ini dipakai oleh Terjemahan offline (menu titik tiga di kartu game) dan oleh terjemahan langsung di dalam game.',
          style: TextStyle(fontSize: 12, color: muted, height: 1.35),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Terjemahan langsung saat bermain'),
          subtitle: const Text('Opsional. Menerjemahkan sambil main, butuh internet.'),
          value: s.autoTranslate,
          onChanged: s.setAutoTranslate,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bahasa tujuan'),
          trailing: DropdownButton<String>(
            value: _langs.contains(s.targetLang) ? s.targetLang : _langs.first,
            items: [for (final l in _langs) DropdownMenuItem(value: l, child: Text(l))],
            onChanged: (v) {
              if (v != null) s.setLang(v);
            },
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final e in _presets.entries)
              ActionChip(
                label: Text(e.key),
                onPressed: () => setState(() {
                  _url.text = e.value[0];
                  _model.text = e.value[1];
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Base URL (kompatibel OpenAI)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _key,
          obscureText: _hideKey,
          decoration: InputDecoration(
            labelText: 'API key',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_hideKey ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _hideKey = !_hideKey),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _model,
          decoration: const InputDecoration(labelText: 'Model', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _glossary,
          minLines: 5,
          maxLines: 10,
          decoration: const InputDecoration(
            labelText: 'Glosarium (satu baris: istilah=terjemahan)',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _saveAi, child: const Text('Simpan')),
      ];

  List<Widget> _debugSection(SettingsStore s) => [
        const Divider(height: 32),
        const Text('Pemecahan masalah', style: TextStyle(fontWeight: FontWeight.w700)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Mode debug'),
          subtitle: const Text('Catat lebih banyak log dan tampilkan lencana merah di menu game saat ada error.'),
          value: s.debug,
          onChanged: s.setDebug,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text('Lihat log debug'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DebugScreen())),
        ),
      ];
}

/// Izin Akses semua file: dibutuhkan agar save game bertahan setelah app dihapus
/// dan untuk mode Tanpa salin. Android hanya mengizinkan mengubahnya lewat halaman sistem.
class _StoragePermissionTile extends StatefulWidget {
  const _StoragePermissionTile();
  @override
  State<_StoragePermissionTile> createState() => _StoragePermissionTileState();
}

class _StoragePermissionTileState extends State<_StoragePermissionTile> with WidgetsBindingObserver {
  bool _ok = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final v = await NativeBridge.hasAllFilesAccess();
    if (mounted) setState(() => _ok = v);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsStore>();
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(context.t('Izin penyimpanan', 'Storage permission')),
      subtitle: Text(_ok
          ? context.t('Aktif (Akses semua file). Save game bertahan walau app dihapus. Untuk mematikan, matikan di halaman yang terbuka.',
              'On (All files access). Game saves survive uninstalling the app. To turn it off, switch it off on the page that opens.')
          : context.t('Mati. Dibutuhkan agar save bertahan setelah app dihapus dan untuk mode Tanpa salin.',
              'Off. Needed so saves survive uninstalling the app and for the No copy mode.')),
      value: _ok,
      // Android tidak mengizinkan mencabut izin lewat kode, jadi dua arah membuka halaman pengaturan sistem
      onChanged: (_) => NativeBridge.requestAllFilesAccess(),
    );
  }
}
