import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_info.dart';
import '../models/game.dart';
import '../services/i18n.dart';
import '../services/library_store.dart';
import '../services/settings_store.dart';
import '../widgets/game_actions.dart';
import '../widgets/game_card.dart';
import 'settings_screen.dart';
import 'translate_screen.dart';

/// Halaman detail satu game: tombol main besar, jalan pintas, dan pengelolaan.
class GameDetailScreen extends StatelessWidget {
  const GameDetailScreen({super.key, required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryStore>();
    context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withAlpha(150);
    // ambil data terbaru (judul bisa berubah setelah diubah)
    final g = lib.games.firstWhere((x) => x.id == game.id, orElse: () => game);

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SizedBox(
            height: 250,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GameCover(game: g, cacheWidth: 900),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.5, 1.0],
                      colors: [Colors.transparent, Theme.of(context).scaffoldBackgroundColor],
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  top: MediaQuery.of(context).padding.top + 8,
                  child: CircleAvatar(
                    backgroundColor: Colors.black.withAlpha(120),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.15)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip(context, g.engine),
                    _chip(context, isCopiedGame(g) ? context.t('Disalin ke app', 'Copied into app') : context.t('Tanpa salin', 'No copy')),
                  ],
                ),
                const SizedBox(height: 16),
                // tombol utama: gradasi biru ke oranye
                Material(
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  color: Colors.transparent,
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [scheme.primary, scheme.secondary]),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: InkWell(
                      onTap: () => playGame(context, g),
                      child: SizedBox(
                        height: 54,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.play_arrow_rounded, color: Color(0xFF14181F), size: 28),
                            const SizedBox(width: 6),
                            Text(context.t('Main Sekarang', 'Play Now'),
                                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Color(0xFF14181F))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text('${context.t('Terakhir dimainkan', 'Last played')}: ${agoText(context, g.lastPlayed)}',
                      style: TextStyle(fontSize: 12.5, color: muted)),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 2.1,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    _tile(context, Icons.translate, context.t('Terjemahan', 'Translation'), context.t('Bertahap, hemat kuota', 'Step by step, saves quota'),
                        () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TranslateScreen(game: g)))),
                    _tile(context, Icons.folder_outlined, context.t('Folder Save', 'Save folder'), context.t('Lihat lokasinya', 'See where it is'),
                        () => _saveInfo(context, g)),
                    _tile(context, Icons.tune, context.t('Atur Kontrol', 'Controls'), context.t('Tombol dan kursor', 'Buttons and cursor'),
                        () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()))),
                    _tile(context, Icons.bug_report_outlined, context.t('Lapor Masalah', 'Report a problem'), context.t('Kirim lewat website', 'Send via the website'),
                        () => _report(context)),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.onSurface.withAlpha(24)),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(context.t('Kelola', 'Manage'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: Text(context.t('Ubah Judul', 'Rename')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => renameGame(context, g),
                      ),
                      ListTile(
                        leading: Icon(Icons.delete_outline, color: Colors.red.shade400),
                        title: Text(context.t('Hapus dari Pustaka', 'Remove from Library'), style: TextStyle(color: Colors.red.shade400)),
                        onTap: () async {
                          final removed = await removeGame(context, g);
                          if (removed && context.mounted) Navigator.of(context).pop();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: scheme.onSurface.withAlpha(26))),
      child: Text(text, style: TextStyle(fontSize: 12, color: scheme.onSurface.withAlpha(190))),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String title, String sub, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(icon, color: scheme.primary, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: scheme.onSurface.withAlpha(150))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _saveInfo(BuildContext context, Game g) {
    final copied = isCopiedGame(g);
    final path = '${g.path}/save';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('Folder Save', 'Save folder')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(copied
                ? ctx.t(
                    'Game ini disalin ke app. Kalau izin "Akses semua file" aktif, save disimpan di folder ArupijiPlay/saves di penyimpanan HP dan tetap ada walau app dihapus. Kalau tidak aktif, save ada di dalam penyimpanan app.',
                    'This game was copied into the app. If the "All files access" permission is on, saves are kept in the ArupijiPlay/saves folder on your phone and survive uninstalling. If it is off, saves are inside the app storage.')
                : ctx.t('Save disimpan di folder save di dalam folder game, sama seperti di PC:', 'Saves are kept in the save folder inside the game folder, same as on PC:')),
            if (!copied) ...[
              const SizedBox(height: 10),
              SelectableText(path, style: const TextStyle(fontSize: 12.5)),
            ],
          ],
        ),
        actions: [
          if (!copied)
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: path));
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(ctx.t('Salin lokasi', 'Copy path')),
            ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t('Tutup', 'Close'))),
        ],
      ),
    );
  }

  Future<void> _report(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final fail = context.t('Tidak bisa membuka browser. Buka manual: ${AppInfo.reportUrl}', 'Could not open the browser. Open it manually: ${AppInfo.reportUrl}');
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(AppInfo.reportUrl), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(fail), duration: const Duration(seconds: 6)));
  }
}
