import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/features.dart';
import '../models/game.dart';
import '../services/i18n.dart';
import '../services/settings_store.dart';
import 'game_actions.dart';

enum GameAction { studio, rename, delete }

/// Sampul game dengan gradasi warna dari judul kalau game tidak punya gambar sampul.
class GameCover extends StatelessWidget {
  const GameCover({super.key, required this.game, this.cacheWidth = 420});
  final Game game;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final cover = game.cover;
    if (cover != null && File(cover).existsSync()) {
      return Image.file(File(cover), fit: BoxFit.cover, cacheWidth: cacheWidth, errorBuilder: (_, __, ___) => _fallback());
    }
    return _fallback();
  }

  Widget _fallback() {
    final title = game.title.trim();
    final initial = title.isEmpty ? '?' : title[0].toUpperCase();
    final hash = title.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    final hue = (hash % 360).toDouble();
    final c1 = HSLColor.fromAHSL(1, hue, 0.50, 0.32).toColor();
    final c2 = HSLColor.fromAHSL(1, (hue + 45) % 360, 0.55, 0.16).toColor();
    return Container(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c1, c2])),
      alignment: Alignment.center,
      child: Text(initial, style: TextStyle(fontSize: 72, fontWeight: FontWeight.w800, color: Colors.white.withAlpha(70))),
    );
  }
}

/// Kartu poster di pustaka. Ketuk untuk membuka detail game, titik tiga untuk menu cepat.
class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, required this.onOpen, required this.onAction});

  final Game game;
  final VoidCallback onOpen;
  final void Function(GameAction) onAction;

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GameCover(game: game),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.45, 1.0],
                    colors: [Colors.transparent, Colors.black.withAlpha(225)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.black.withAlpha(150), borderRadius: BorderRadius.circular(8)),
                child: Text(engineShort(game.engine),
                    style: const TextStyle(fontSize: 11, color: Color(0xFFDDE6F0), fontWeight: FontWeight.w700)),
              ),
            ),
            Positioned(
              right: 2,
              top: 2,
              child: PopupMenuButton<GameAction>(
                icon: const Icon(Icons.more_vert, size: 20, color: Colors.white),
                onSelected: onAction,
                itemBuilder: (_) => [
                  if (Features.showTranslation)
                    PopupMenuItem(value: GameAction.studio, child: Text(context.t('Terjemahan', 'Translation'))),
                  PopupMenuItem(value: GameAction.rename, child: Text(context.t('Ubah judul', 'Rename'))),
                  PopupMenuItem(value: GameAction.delete, child: Text(context.t('Hapus dari pustaka', 'Remove from library'))),
                ],
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Text(
                game.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  height: 1.2,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
