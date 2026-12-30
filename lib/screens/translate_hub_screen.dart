import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/translate_config.dart';
import '../services/i18n.dart';
import '../services/library_store.dart';
import '../services/settings_store.dart';
import '../widgets/game_actions.dart';
import '../widgets/game_card.dart';
import 'translate_screen.dart';

/// Tab Terjemahan: pilih game yang mau diterjemahkan. Pengerjaannya bertahap di layar terjemahan.
class TranslateHubScreen extends StatelessWidget {
  const TranslateHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryStore>();
    context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withAlpha(150);
    return Scaffold(
      appBar: AppBar(title: Row(children: [
        Icon(Icons.translate, color: scheme.primary),
        const SizedBox(width: 10),
        Text(context.t('Terjemahan', 'Translation')),
      ])),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.onSurface.withAlpha(24)),
            ),
            child: Text(
              context.t(
                  'Terjemahkan game bertahap supaya hemat kuota. Pilih game, ekstrak teksnya (gratis), centang bagian yang mau diterjemahkan, cek dan edit hasilnya, lalu terapkan ke game.',
                  'Translate a game step by step to save quota. Pick a game, extract its text (free), tick the parts to translate, review and edit the result, then apply it to the game.'),
              style: TextStyle(height: 1.45, color: scheme.onSurface.withAlpha(190)),
            ),
          ),
          if (!TranslateConfig.ready)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                context.t('Layanan terjemahan belum diaktifkan di versi app ini. Ekstrak dan edit teks tetap bisa dipakai.',
                    'The translation service is not enabled in this app version. Extracting and editing text still work.'),
                style: TextStyle(fontSize: 12.5, color: Colors.orange.shade300),
              ),
            ),
          const SizedBox(height: 14),
          if (lib.games.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(context.t('Belum ada game di Pustaka. Tambahkan game dulu.', 'No games in the Library yet. Add a game first.'),
                    textAlign: TextAlign.center, style: TextStyle(color: muted)),
              ),
            )
          else
            for (final g in lib.games)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TranslateScreen(game: g))),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(width: 64, height: 64, child: GameCover(game: g, cacheWidth: 160)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                const SizedBox(height: 3),
                                Text('${engineShort(g.engine)}  ·  ${context.t('Buka studio terjemahan', 'Open translation studio')}',
                                    style: TextStyle(fontSize: 12.5, color: muted)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: muted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
