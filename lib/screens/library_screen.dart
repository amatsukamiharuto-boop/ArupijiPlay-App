import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/features.dart';
import '../models/game.dart';
import '../services/i18n.dart';
import '../services/library_store.dart';
import '../services/native_bridge.dart';
import '../services/settings_store.dart';
import '../widgets/game_card.dart';
import 'onboarding_screen.dart';
import 'translate_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _q = '';
  String _sort = 'recent'; // recent, az, added
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Game> _view(List<Game> all) {
    final q = _q.trim().toLowerCase();
    final list = all.where((g) => q.isEmpty || g.title.toLowerCase().contains(q)).toList();
    if (_sort == 'az') {
      list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (_sort == 'added') {
      list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    }
    // 'recent' mengikuti urutan LibraryStore: terakhir dimainkan lebih dulu
    return list;
  }

  Game? _lastPlayed(List<Game> all) {
    for (final g in all) {
      if (g.lastPlayed > 0) return g;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryStore>();
    context.watch<SettingsStore>(); // supaya teks ikut berganti saat bahasa diubah
    final shown = _view(lib.games);
    final last = _q.trim().isEmpty ? _lastPlayed(lib.games) : null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _header(context, lib)),
            if (lib.busy) SliverToBoxAdapter(child: _ImportBanner(lib: lib)),
            if (lib.games.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(onAdd: lib.busy ? null : () => _add(context)),
              )
            else ...[
              if (last != null)
                SliverToBoxAdapter(child: _Hero(game: last, onPlay: () => _play(context, last))),
              SliverToBoxAdapter(child: _sortChips(context)),
              if (shown.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(context.t('Tidak ada game dengan judul itu', 'No game matches that title'),
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withAlpha(150))),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 190,
                      childAspectRatio: 0.7,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (_, i) {
                        final g = shown[i];
                        return GameCard(
                          game: g,
                          onPlay: () => _play(context, g),
                          onAction: (a) => _onAction(context, g, a),
                        );
                      },
                      childCount: shown.length,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      floatingActionButton: lib.games.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: lib.busy ? null : () => _add(context),
              shape: const StadiumBorder(),
              icon: const Icon(Icons.add),
              label: Text(context.t('Tambah Game', 'Add Game')),
            ),
    );
  }

  Widget _header(BuildContext context, LibraryStore lib) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withAlpha(150);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShaderMask(
                      shaderCallback: (r) =>
                          LinearGradient(colors: [scheme.primary, scheme.secondary]).createShader(r),
                      child: const Text('ArupijiPlay',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.4, color: Colors.white)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.t('${lib.games.length} game di pustaka', '${lib.games.length} games in your library'),
                      style: TextStyle(fontSize: 12.5, color: muted),
                    ),
                  ],
                ),
              ),
              if (lib.games.isNotEmpty)
                IconButton(
                  tooltip: context.t('Cari', 'Search'),
                  icon: Icon(_searching ? Icons.close : Icons.search),
                  onPressed: () => setState(() {
                    _searching = !_searching;
                    if (!_searching) {
                      _q = '';
                      _search.clear();
                    }
                  }),
                ),
            ],
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 12, 4),
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  hintText: context.t('Cari judul game', 'Search game title'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sortChips(BuildContext context) {
    final items = <MapEntry<String, String>>[
      MapEntry('recent', context.t('Terakhir dimainkan', 'Recently played')),
      MapEntry('added', context.t('Baru ditambah', 'Newest')),
      MapEntry('az', 'A-Z'),
    ];
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        children: [
          for (final e in items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(e.value),
                selected: _sort == e.key,
                onSelected: (_) => setState(() => _sort = e.key),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final lib = context.read<LibraryStore>();
    final messenger = ScaffoldMessenger.of(context);
    final linkText = context.t(
        'Game dibuka langsung dari foldernya, langsung siap. Cocok untuk game besar. '
            'Butuh izin Akses semua file. Jangan hapus atau pindahkan foldernya.',
        'The game opens straight from its folder and is ready right away. Good for big games. '
            'Needs the All files access permission. Do not delete or move the folder.');
    final copyText = context.t(
        'Game disalin ke penyimpanan app. Folder asli boleh dihapus, tapi game besar butuh waktu lama dan ruang ganda.',
        'The game is copied into the app storage. You may delete the original folder, but big games take long and use double the space.');
    final mode = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.bolt),
              title: Text(ctx.t('Tanpa salin (cepat)', 'No copy (fast)')),
              subtitle: Text(linkText),
              onTap: () => Navigator.pop(ctx, 'link'),
            ),
            ListTile(
              leading: const Icon(Icons.copy_all),
              title: Text(ctx.t('Salin ke app', 'Copy into app')),
              subtitle: Text(copyText),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (mode == null || !context.mounted) return;

    if (mode == 'link' && !await NativeBridge.hasAllFilesAccess()) {
      await NativeBridge.requestAllFilesAccess();
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(context.t(
            'Izinkan "Akses semua file" untuk ArupijiPlay, lalu kembali ke app dan tekan Tambah Game lagi.',
            'Allow "All files access" for ArupijiPlay, then come back and tap Add Game again.')),
      ));
      return;
    }
    final r = await lib.addGame(link: mode == 'link');
    if (r == null || !context.mounted) return;
    final msg = r.isOk
        ? context.t('${r.title} ditambahkan (${r.engine})', '${r.title} added (${r.engine})')
        : context.t('Gagal menambah game: ${r.error}', 'Could not add the game: ${r.error}');
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _play(BuildContext context, Game g) async {
    final lib = context.read<LibraryStore>();
    final settings = context.read<SettingsStore>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await lib.play(g, settings);
    } on PlatformException catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(
          content: Text(context.t('Tidak bisa membuka game: ${e.message}', 'Could not open the game: ${e.message}'))));
    }
  }

  Future<void> _onAction(BuildContext context, Game g, GameAction a) async {
    final lib = context.read<LibraryStore>();
    if (a == GameAction.studio) {
      if (Features.showTranslation) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TranslateScreen(game: g)));
      }
      return;
    }
    if (a == GameAction.rename) {
      final c = TextEditingController(text: g.title);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.t('Ubah judul', 'Rename')),
          content: TextField(controller: c, autofocus: true),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Batal', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Simpan', 'Save'))),
          ],
        ),
      );
      if (ok == true) await lib.rename(g, c.text);
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.t('Hapus game?', 'Remove game?')),
          content: Text(ctx.t(
              '"${g.title}" dihapus dari pustaka. Kalau game ini disalin ke app, salinannya ikut dihapus. Folder asli dan folder save tidak disentuh.',
              '"${g.title}" will be removed from the library. If it was copied into the app, that copy is deleted too. The original folder and the save folder are not touched.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Batal', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Hapus', 'Remove'))),
          ],
        ),
      );
      if (ok == true) await lib.remove(g);
    }
  }
}

/// Kartu besar untuk game yang terakhir dimainkan.
class _Hero extends StatelessWidget {
  const _Hero({required this.game, required this.onPlay});
  final Game game;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cover = game.cover;
    final File? file = (cover != null && File(cover).existsSync()) ? File(cover) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: scheme.primary.withAlpha(40),
          child: InkWell(
            onTap: onPlay,
            child: SizedBox(
              height: 160,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (file != null)
                    Image.file(file, fit: BoxFit.cover, cacheWidth: 600, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Colors.black.withAlpha(215), Colors.black.withAlpha(80)],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('LANJUTKAN BERMAIN', 'CONTINUE PLAYING'),
                          style: const TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: Color(0xFF8FD0F7)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          game.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white, height: 1.15),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: onPlay,
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: Text(context.t('Main', 'Play')),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 116,
              height: 116,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [scheme.primary.withAlpha(70), scheme.secondary.withAlpha(60)],
                ),
              ),
              child: Icon(Icons.folder_open_rounded, size: 54, color: scheme.primary),
            ),
            const SizedBox(height: 20),
            Text(context.t('Belum ada game', 'No games yet'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              context.t(
                  'Tekan Tambah Game lalu pilih folder game RPG Maker MV atau MZ (yang berisi index.html atau folder www).',
                  'Tap Add Game, then pick an RPG Maker MV or MZ game folder (one that has index.html or a www folder).'),
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.45, color: scheme.onSurface.withAlpha(190)),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: Text(context.t('Tambah Game', 'Add Game')),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => const OnboardingScreen(replay: true))),
                  icon: const Icon(Icons.help_outline, size: 18),
                  label: Text(context.t('Lihat panduan', 'View guide')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ImportBanner extends StatelessWidget {
  const _ImportBanner({required this.lib});
  final LibraryStore lib;

  String _phase(BuildContext context) {
    final p = lib.importPhase;
    if (p.startsWith('Menyalin')) return context.t('Menyalin file game...', 'Copying game files...');
    if (p.startsWith('Menyiapkan')) return context.t('Menyiapkan data game...', 'Preparing game data...');
    return context.t('Membaca daftar file...', 'Reading file list...');
  }

  @override
  Widget build(BuildContext context) {
    String text;
    if (lib.importWaiting) {
      text = context.t('Menunggu pilihan folder...', 'Waiting for the folder choice...');
    } else if (lib.importTotalMb > 0) {
      text = context.t(
          '${_phase(context)}  ${lib.importDoneMb} dari ${lib.importTotalMb} MB  (${lib.importDoneFiles}/${lib.importTotalFiles} file)',
          '${_phase(context)}  ${lib.importDoneMb} of ${lib.importTotalMb} MB  (${lib.importDoneFiles}/${lib.importTotalFiles} files)');
    } else {
      text = _phase(context);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: lib.importProgress, minHeight: 6),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
              if (lib.canCancel)
                TextButton(onPressed: lib.cancelImport, child: Text(context.t('Batal', 'Cancel'))),
            ],
          ),
        ],
      ),
    );
  }
}
