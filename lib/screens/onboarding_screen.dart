import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/i18n.dart';
import '../services/native_bridge.dart';
import '../services/settings_store.dart';
import 'home_shell.dart';

/// Panduan singkat untuk pengguna baru. Tampil sekali setelah animasi pembuka
/// dan bisa dibuka lagi dari halaman Tentang.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.replay = false});

  /// true kalau dibuka lagi dari Tentang: selesai berarti kembali, bukan masuk ke beranda.
  final bool replay;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with WidgetsBindingObserver {
  static const _count = 5;
  final _pages = PageController();
  int _page = 0;
  bool _permOk = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPerm();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    super.dispose();
  }

  // Pengguna kembali dari halaman izin sistem: status langsung diperbarui
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPerm();
  }

  Future<void> _checkPerm() async {
    final v = await NativeBridge.hasAllFilesAccess();
    if (mounted && v != _permOk) setState(() => _permOk = v);
  }

  /// Baris status izin: hijau kalau aktif, kalau belum ada tombol untuk memberi izin.
  Widget _permTile(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = _permOk ? const Color(0xFF3FB950) : scheme.secondary;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: _box(context),
      child: Row(
        children: [
          Icon(_permOk ? Icons.check_circle : Icons.error_outline, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _permOk
                  ? context.t('Akses semua file aktif', 'All files access is on')
                  : context.t('Akses semua file belum aktif', 'All files access is off'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (!_permOk)
            TextButton(
              onPressed: NativeBridge.requestAllFilesAccess,
              child: Text(context.t('Aktifkan', 'Turn on')),
            ),
        ],
      ),
    );
  }

  Future<void> _finish() async {
    final settings = context.read<SettingsStore>();
    await settings.setOnboardingDone(true);
    if (!mounted) return;
    if (widget.replay) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, __, ___) => const HomeShell(),
      transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
    ));
  }

  // ------------------------------------------------------------ bahan penyusun

  Color _muted(BuildContext context) => Theme.of(context).colorScheme.onSurface.withAlpha(185);

  Widget _frame(BuildContext context, String title, List<Widget> children) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.15)),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _text(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: TextStyle(fontSize: 14.5, height: 1.5, color: _muted(context))),
      );

  BoxDecoration _box(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: scheme.onSurface.withAlpha(26)),
    );
  }

  // --------------------------------------------------------------- halaman 1

  Widget _welcome(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ShaderMask(
                shaderCallback: (r) =>
                    LinearGradient(colors: [scheme.primary, scheme.secondary]).createShader(r),
                child: const Text('ArupijiPlay',
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: -0.5, color: Colors.white)),
              ),
              const SizedBox(height: 6),
              Text(context.t('Main game RPG Maker di HP, tanpa ribet.', 'Play RPG Maker games on your phone, no fuss.'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.3)),
              const SizedBox(height: 18),
              _text(
                  context,
                  context.t(
                      'Bisa untuk game MV, MZ, dan game HTML biasa. Gratis, dan tidak perlu pasang plugin apa pun.',
                      'Works with MV games, MZ games, and plain HTML games. Free, and there is no plugin to install.')),
              _text(
                  context,
                  context.t(
                      'Habis ini ada panduan singkat, lima layar saja. Cukup untuk tahu cara memasukkan game dan memainkannya.',
                      'Next is a short guide, just five screens. Enough to know how to add a game and play it.')),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- halaman 2

  Widget _folder(BuildContext context) {
    final tree = 'NamaGame/\n'
        '  index.html   <- ${context.t('harus ada', 'required')}\n'
        '  js/\n'
        '  data/\n'
        '  img/\n'
        '  audio/';
    return _frame(context, context.t('Siapkan folder game dulu', 'Get the game folder ready'), [
      _text(
          context,
          context.t('Yang nanti kamu pilih adalah folder game yang sudah diekstrak, bukan file zip. Isinya kurang lebih seperti ini:',
              'What you will pick is the extracted game folder, not a zip file. It looks roughly like this:')),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: _box(context),
        child: Text(tree, style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.6)),
      ),
      const SizedBox(height: 14),
      _text(
          context,
          context.t('Kadang index.html ada di dalam folder bernama www. Itu juga bisa dipakai.',
              'Sometimes index.html sits inside a folder called www. That works too.')),
      _text(
          context,
          context.t('Game masih berupa zip? Ekstrak dulu lewat aplikasi file manager di HP-mu.',
              'Game still a zip? Extract it first with a file manager app on your phone.')),
    ]);
  }

  // --------------------------------------------------------------- halaman 3

  Widget _option(BuildContext context, IconData icon, String title, String tag, List<String> lines) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _box(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: scheme.primary.withAlpha(32), borderRadius: BorderRadius.circular(20)),
                child: Text(tag, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: scheme.primary)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text('\u2022 $l', style: TextStyle(fontSize: 13.5, height: 1.4, color: _muted(context))),
            ),
        ],
      ),
    );
  }

  Widget _add(BuildContext context) {
    return _frame(context, context.t('Masukkan game ke pustaka', 'Add the game to your library'), [
      _text(
          context,
          context.t('Di halaman Pustaka, tekan Tambah Game. Ada dua cara memasukkan game:',
              'On the Library page, tap Add Game. There are two ways to add a game:')),
      _option(context, Icons.bolt, context.t('Tanpa salin', 'No copy'), context.t('Cepat', 'Fast'), [
        context.t('Game dibuka langsung dari foldernya.', 'The game opens straight from its folder.'),
        context.t('Butuh izin Akses semua file.', 'Needs the All files access permission.'),
        context.t('Foldernya jangan dihapus atau dipindah.', 'Do not delete or move the folder.'),
      ]),
      _option(context, Icons.copy_all, context.t('Salin ke app', 'Copy into app'), context.t('Aman', 'Safe'), [
        context.t('Game disalin ke penyimpanan app.', 'The game is copied into app storage.'),
        context.t('Folder aslinya boleh dihapus.', 'You can delete the original folder.'),
        context.t('Game besar butuh waktu lebih lama dan ruang dua kali lipat.', 'Big games take longer and need double the space.'),
      ]),
      _permTile(context),
    ]);
  }

  // --------------------------------------------------------------- halaman 4

  Widget _arm(IconData icon) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
        child: Icon(icon, size: 18, color: Colors.white70),
      );

  Widget _round(String label) => Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white24, border: Border.all(color: Colors.white38)),
        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  // Gambar mini layar game: ikon menu, D-pad, dan tombol aksi seperti yang muncul di dalam game
  Widget _screenMock() {
    return Container(
      height: 150,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 8,
            top: 8,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(7)),
              child: const Icon(Icons.menu, size: 15, color: Colors.white70),
            ),
          ),
          Positioned(
            left: 16,
            bottom: 14,
            child: SizedBox(
              width: 66,
              height: 66,
              child: Stack(
                children: [
                  Positioned(left: 22, top: 0, child: _arm(Icons.arrow_drop_up)),
                  Positioned(left: 22, top: 44, child: _arm(Icons.arrow_drop_down)),
                  Positioned(left: 0, top: 22, child: _arm(Icons.arrow_left)),
                  Positioned(left: 44, top: 22, child: _arm(Icons.arrow_right)),
                ],
              ),
            ),
          ),
          Positioned(right: 18, top: 14, child: _round('Esc')),
          Positioned(right: 18, bottom: 44, child: _round('Z')),
          Positioned(right: 58, bottom: 16, child: _round('X')),
          Positioned(right: 62, top: 14, child: _round('Q')),
        ],
      ),
    );
  }

  Widget _play(BuildContext context) {
    return _frame(context, context.t('Cara mainnya', 'How to play'), [
      _screenMock(),
      const SizedBox(height: 14),
      _text(
          context,
          context.t(
              'Ketuk kartu game untuk mulai. D-pad ada di kiri. Di kanan ada Z untuk OK, X untuk batal atau buka menu game, dan Shift untuk lari.',
              'Tap a game card to start. The D-pad is on the left. On the right, Z is OK, X cancels or opens the game menu, and Shift runs.')),
      _text(
          context,
          context.t(
              'Ikon garis tiga di pojok kiri atas berisi tombol layar, mode hemat, Cheat, dan Fix Crash kalau game macet.',
              'The three-line icon at the top left holds the on-screen buttons, power saver, Cheat, and Fix Crash for when a game freezes.')),
      _text(
          context,
          context.t('Game HTML biasa bisa langsung disentuh. Kalau butuh kursor, nyalakan Mode kursor di Pengaturan.',
              'Plain HTML games can be touched directly. If you need a cursor, turn on Cursor mode in Settings.')),
    ]);
  }

  // --------------------------------------------------------------- halaman 5

  Widget _row(BuildContext context, IconData icon, String title, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: scheme.primary.withAlpha(30), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(fontSize: 13.5, height: 1.4, color: _muted(context))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tune(BuildContext context) {
    return _frame(context, context.t('Terakhir, atur sedikit', 'Last, tweak a few things'), [
      _text(context, context.t('Semuanya ada di halaman Pengaturan.', 'It is all in the Settings page.')),
      const SizedBox(height: 4),
      _row(
          context,
          Icons.open_with,
          context.t('Mode tombol', 'Button mode'),
          context.t('Pilih Tetap kalau mau langsung main. Pilih Bisa diatur kalau mau menggeser dan mengubah ukuran tombol.',
              'Pick Fixed to just play. Pick Editable if you want to move and resize the buttons.')),
      _row(
          context,
          Icons.speed,
          context.t('Mode performa', 'Performance mode'),
          context.t('Pilih Hemat kalau RAM HP hanya 2-3 GB atau game terasa berat.',
              'Pick Saver if your phone has only 2-3 GB of RAM or a game feels heavy.')),
      _row(
          context,
          Icons.sd_storage_outlined,
          context.t('Izin penyimpanan', 'Storage permission'),
          context.t('Nyalakan Akses semua file supaya save tetap aman walau app dihapus.',
              'Turn on All files access so your saves stay safe even if the app is uninstalled.')),
      _row(
          context,
          Icons.bug_report_outlined,
          context.t('Menemukan bug?', 'Found a bug?'),
          context.t('Buka Pengaturan, lalu Lainnya dan pilih Lapor Bug / Error.', 'Open Settings, then More and pick Report a Bug / Error.')),
    ]);
  }

  // ------------------------------------------------------------------- layar

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    final last = _page == _count - 1;
    final pages = <Widget>[
      _welcome(context),
      _folder(context),
      _add(context),
      _play(context),
      _tune(context),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: const [
                      ButtonSegment(value: 'id', label: Text('ID')),
                      ButtonSegment(value: 'en', label: Text('EN')),
                    ],
                    selected: {s.appLang},
                    onSelectionChanged: (v) => s.setAppLang(v.first),
                  ),
                  const Spacer(),
                  if (!last) TextButton(onPressed: _finish, child: Text(context.t('Lewati', 'Skip'))),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _page = i),
                children: pages,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
              child: Row(
                children: [
                  for (var i = 0; i < _count; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: i == _page ? scheme.primary : scheme.onSurface.withAlpha(50),
                      ),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: last
                        ? _finish
                        : () => _pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                    child: Text(last ? context.t('Mulai', 'Get started') : context.t('Lanjut', 'Next')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
