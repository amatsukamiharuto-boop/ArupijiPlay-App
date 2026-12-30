import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/game.dart';
import '../services/i18n.dart';
import '../services/library_store.dart';
import '../services/native_bridge.dart';
import '../services/settings_store.dart';
import '../widgets/game_actions.dart';
import '../widgets/game_card.dart';
import 'game_detail_screen.dart';
import 'onboarding_screen.dart';
import 'translate_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _q = '';
  String _filter = 'ALL'; // ALL, MV, MZ, HTML
  bool _grid = true;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Game> _view(List<Game> all) {
    final q = _q.trim().toLowerCase();
    return all
        .where((g) => (_filter == 'ALL' || engineShort(g.engine) == _filter) && (q.isEmpty || g.title.toLowerCase().contains(q)))
        .toList();
  }

  Game? _lastPlayed(List<Game> all) {
    for (final g in all) {
      if (g.lastPlayed > 0) return g; // LibraryStore sudah mengurutkan: terakhir dimainkan lebih dulu
    }
    return null;
  }

  void _open(BuildContext context, Game g) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GameDetailScreen(game: g)));
  }

  Future<void> _onAction(BuildContext context, Game g, GameAction a) async {
    if (a == GameAction.studio) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TranslateScreen(game: g)));
    } else if (a == GameAction.rename) {
      await renameGame(context, g);
    } else {
      await removeGame(context, g);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryStore>();
    context.watch<SettingsStore>(); // supaya teks ikut berganti saat bahasa diubah
    final shown = _view(lib.games);
    final hero = (_q.trim().isEmpty && _filter == 'ALL') ? _lastPlayed(lib.games) : null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _header(context, lib)),
            if (lib.busy) SliverToBoxAdapter(child: _ImportBanner(lib: lib)),
            if (lib.games.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _EmptyState(onAdd: lib.busy ? null : () => _add(context)))
            else ...[
              SliverToBoxAdapter(child: _searchBar(context)),
              SliverToBoxAdapter(child: _filters(context)),
              if (hero != null)
                SliverToBoxAdapter(child: _Hero(game: hero, onOpen: () => _open(context, hero), onPlay: () => playGame(context, hero))),
              if (shown.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(context.t('Tidak ada game yang cocok', 'No game matches'),
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withAlpha(150))),
                    ),
                  ),
                )
              else if (_grid)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      childAspectRatio: 0.72,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (_, i) {
                        final g = shown[i];
                        return GameCard(game: g, onOpen: () => _open(context, g), onAction: (a) => _onAction(context, g, a));
                      },
                      childCount: shown.length,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (_, i) {
                        final g = shown[i];
                        return _ListRow(game: g, onOpen: () => _open(context, g), onAction: (a) => _onAction(context, g, a));
                      },
                      childCount: shown.length,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, LibraryStore lib) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Icon(Icons.sports_esports, color: scheme.primary, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Arupiji'),
                    TextSpan(text: 'Play', style: TextStyle(color: scheme.primary)),
                  ]),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.1),
                ),
                Text(context.t('${lib.games.length} game', '${lib.games.length} games'),
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurface.withAlpha(150))),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: lib.busy ? null : () => _add(context),
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.t('Tambah', 'Add')),
          ),
        ],
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TextField(
        controller: _search,
        onChanged: (v) => setState(() => _q = v),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: scheme.surface,
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: _q.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() {
                    _q = '';
                    _search.clear();
                  }),
                ),
          hintText: context.t('Cari judul game...', 'Search game title...'),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.onSurface.withAlpha(24))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.onSurface.withAlpha(24))),
        ),
      ),
    );
  }

  Widget _filters(BuildContext context) {
    final items = <MapEntry<String, String>>[
      MapEntry('ALL', context.t('Semua', 'All')),
      const MapEntry('MV', 'MV'),
      const MapEntry('MZ', 'MZ'),
      const MapEntry('HTML', 'HTML'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final e in items)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _filter == e.key,
                        onSelected: (_) => setState(() => _filter = e.key),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: _grid ? context.t('Tampilan daftar', 'List view') : context.t('Tampilan kotak', 'Grid view'),
            icon: Icon(_grid ? Icons.view_list_rounded : Icons.grid_view_rounded),
            onPressed: () => setState(() => _grid = !_grid),
          ),
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final lib = context.read<LibraryStore>();
    final messenger = ScaffoldMessenger.of(context);
    final mode = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddSheet(),
    );
    if (mode == null || !context.mounted) return;

    if (mode == 'link' && !await NativeBridge.hasAllFilesAccess()) {
      await NativeBridge.requestAllFilesAccess();
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(context.t(
            'Izinkan "Akses semua file" untuk ArupijiPlay, lalu kembali ke app dan tekan Tambah lagi.',
            'Allow "All files access" for ArupijiPlay, then come back and tap Add again.')),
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
}

/// Lembar "Tambah Game": status izin, dua cara menambah, lalu pilih folder.
class _AddSheet extends StatefulWidget {
  const _AddSheet();
  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> with WidgetsBindingObserver {
  String _mode = 'link';
  late Future<bool> _perm = NativeBridge.hasAllFilesAccess();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // kembali dari halaman izin sistem: baca ulang statusnya
    if (state == AppLifecycleState.resumed) setState(() => _perm = NativeBridge.hasAllFilesAccess());
  }

  Widget _option(String value, IconData icon, String title, String body, {String? badge}) {
    final scheme = Theme.of(context).colorScheme;
    final on = _mode == value;
    return GestureDetector(
      onTap: () => setState(() => _mode = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: on ? scheme.primary.withAlpha(24) : scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? scheme.primary : scheme.onSurface.withAlpha(30), width: on ? 1.6 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: on ? scheme.primary : scheme.onSurface.withAlpha(170), size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                      if (badge != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: scheme.primary.withAlpha(40), borderRadius: BorderRadius.circular(10)),
                          child: Text(badge, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: scheme.primary)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(body, style: TextStyle(fontSize: 12.5, height: 1.4, color: scheme.onSurface.withAlpha(170))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.t('Tambah Game', 'Add Game'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            FutureBuilder<bool>(
              future: _perm,
              builder: (_, snap) {
                final ok = snap.data == true;
                final c = ok ? Colors.green : Colors.orange;
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.withAlpha(30), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withAlpha(90))),
                  child: Row(
                    children: [
                      Icon(ok ? Icons.check_circle : Icons.info_outline, color: ok ? Colors.green.shade400 : Colors.orange.shade300),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ok ? context.t('Akses semua file: Aktif', 'All files access: On') : context.t('Akses semua file: Mati', 'All files access: Off'),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              ok
                                  ? context.t('Save aman walau app dihapus', 'Saves stay safe even if the app is removed')
                                  : context.t('Dibutuhkan untuk Tanpa salin, dan supaya save bertahan', 'Needed for No copy, and so saves survive'),
                              style: TextStyle(fontSize: 12, color: scheme.onSurface.withAlpha(170)),
                            ),
                          ],
                        ),
                      ),
                      if (!ok) TextButton(onPressed: NativeBridge.requestAllFilesAccess, child: Text(context.t('Izinkan', 'Allow'))),
                    ],
                  ),
                );
              },
            ),
            _option(
              'link',
              Icons.bolt,
              context.t('Tanpa salin', 'No copy'),
              context.t('Langsung siap main dan hemat ruang. Folder asli jangan dihapus atau dipindah.',
                  'Ready to play right away and saves space. Do not delete or move the original folder.'),
              badge: context.t('Direkomendasikan', 'Recommended'),
            ),
            _option(
              'copy',
              Icons.copy_all,
              context.t('Salin ke app', 'Copy into app'),
              context.t('Folder asli boleh dihapus, tapi butuh waktu dan ruang dua kali lipat.',
                  'You can delete the original folder, but it takes longer and needs double the space.'),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, _mode),
                child: Text(context.t('Pilih Folder Game', 'Choose Game Folder'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu besar untuk game yang terakhir dimainkan.
class _Hero extends StatelessWidget {
  const _Hero({required this.game, required this.onOpen, required this.onPlay});
  final Game game;
  final VoidCallback onOpen;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: scheme.surface,
          child: InkWell(
            onTap: onOpen,
            child: SizedBox(
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GameCover(game: game, cacheWidth: 700),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Colors.black.withAlpha(225), Colors.black.withAlpha(70)],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.t('LANJUTKAN BERMAIN', 'CONTINUE PLAYING'),
                            style: const TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: Color(0xFF9CCBE8))),
                        const SizedBox(height: 4),
                        Text(game.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white)),
                        const SizedBox(height: 2),
                        Text(
                          '${context.t('Dimainkan', 'Played')} ${agoText(context, game.lastPlayed)}  ·  ${engineShort(game.engine)}',
                          style: TextStyle(fontSize: 12, color: Colors.white.withAlpha(190)),
                        ),
                        const SizedBox(height: 10),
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

class _ListRow extends StatelessWidget {
  const _ListRow({required this.game, required this.onOpen, required this.onAction});
  final Game game;
  final VoidCallback onOpen;
  final void Function(GameAction) onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(width: 62, height: 62, child: GameCover(game: game, cacheWidth: 160)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 3),
                      Text('${engineShort(game.engine)}  ·  ${agoText(context, game.lastPlayed)}',
                          style: TextStyle(fontSize: 12.5, color: scheme.onSurface.withAlpha(150))),
                    ],
                  ),
                ),
                PopupMenuButton<GameAction>(
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: GameAction.studio, child: Text(context.t('Terjemahan', 'Translation'))),
                    PopupMenuItem(value: GameAction.rename, child: Text(context.t('Ubah judul', 'Rename'))),
                    PopupMenuItem(value: GameAction.delete, child: Text(context.t('Hapus dari pustaka', 'Remove from library'))),
                  ],
                ),
              ],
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
              width: 112,
              height: 112,
              decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primary.withAlpha(34)),
              child: Icon(Icons.folder_open_rounded, size: 52, color: scheme.primary),
            ),
            const SizedBox(height: 20),
            Text(context.t('Belum ada game', 'No games yet'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              context.t('Tekan Tambah lalu pilih folder game RPG Maker MV atau MZ (yang berisi index.html atau folder www).',
                  'Tap Add, then pick an RPG Maker MV or MZ game folder (one that has index.html or a www folder).'),
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.45, color: scheme.onSurface.withAlpha(190)),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text(context.t('Tambah Game', 'Add Game'))),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OnboardingScreen(replay: true))),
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: lib.importProgress, minHeight: 6)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
              if (lib.canCancel) TextButton(onPressed: lib.cancelImport, child: Text(context.t('Batal', 'Cancel'))),
            ],
          ),
        ],
      ),
    );
  }
}
