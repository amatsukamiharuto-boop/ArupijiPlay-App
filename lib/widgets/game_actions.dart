import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/game.dart';
import '../services/i18n.dart';
import '../services/library_store.dart';
import '../services/settings_store.dart';

/// Ubah judul game lewat dialog. Judul kosong tidak disimpan.
Future<void> renameGame(BuildContext context, Game g) async {
  final lib = context.read<LibraryStore>();
  final c = TextEditingController(text: g.title);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.t('Ubah judul', 'Rename')),
      content: TextField(
        controller: c,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => Navigator.pop(ctx, true),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Batal', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Simpan', 'Save'))),
      ],
    ),
  );
  if (ok == true && c.text.trim().isNotEmpty) await lib.rename(g, c.text);
}

/// Hapus game dari pustaka setelah konfirmasi. Mengembalikan true kalau jadi dihapus.
Future<bool> removeGame(BuildContext context, Game g) async {
  final lib = context.read<LibraryStore>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.t('Hapus game?', 'Remove game?')),
      content: Text(ctx.t(
          '"${g.title}" dihapus dari pustaka. Kalau game ini disalin ke app, salinannya ikut dihapus. Folder asli dan folder save tidak disentuh.',
          '"${g.title}" will be removed from the library. If it was copied into the app, that copy is deleted too. The original folder and the save folder are not touched.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Batal', 'Cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ctx.t('Hapus', 'Remove')),
        ),
      ],
    ),
  );
  if (ok == true) {
    await lib.remove(g);
    return true;
  }
  return false;
}

/// "MV", "MZ", atau "HTML" dari nama engine yang disimpan.
String engineShort(String engine) {
  final e = engine.toUpperCase();
  if (e.contains('MZ')) return 'MZ';
  if (e.contains('MV')) return 'MV';
  return 'HTML';
}

/// Game disalin ke penyimpanan app (bukan dibuka langsung dari foldernya).
bool isCopiedGame(Game g) => g.path.contains('/files/games/');

/// "2 jam lalu", "3 hari lalu", dan seterusnya.
String agoText(BuildContext context, int ms) {
  if (ms <= 0) return context.t('Belum pernah dimainkan', 'Never played');
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return context.t('baru saja', 'just now');
  if (d.inMinutes < 60) return context.t('${d.inMinutes} menit lalu', '${d.inMinutes} min ago');
  if (d.inHours < 24) return context.t('${d.inHours} jam lalu', '${d.inHours} h ago');
  return context.t('${d.inDays} hari lalu', '${d.inDays} d ago');
}

/// Buka game. Kalau gagal, tampilkan penyebabnya.
Future<void> playGame(BuildContext context, Game g) async {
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
