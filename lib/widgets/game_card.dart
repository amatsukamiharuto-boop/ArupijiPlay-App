import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/features.dart';
import '../models/game.dart';
import '../services/i18n.dart';
import '../services/settings_store.dart';

enum GameAction { studio, rename, delete }

/// Kartu poster: sampul memenuhi kartu, judul di atas gradasi gelap. Ketuk kartu untuk main.
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.game,
    required this.onPlay,
    required this.onAction,
  });

  final Game game;
  final VoidCallback onPlay;
  final void Function(GameAction) onAction;

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: scheme.surface,
      elevation: dark ? 0 : 2,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPlay,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _poster(),
            // gradasi supaya judul tetap terbaca di atas sampul yang terang
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.42, 1.0],
                    colors: [Colors.transparent, Colors.black.withAlpha(220)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(150),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(game.engine.replaceFirst('RPG Maker ', ''),
                    style: const TextStyle(fontSize: 11, color: Color(0xFF8FD0F7), fontWeight: FontWeight.w700)),
              ),
            ),
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(100),
                  shape: BoxShape.circle,
                ),
                child: PopupMenuButton<GameAction>(
                  icon: const Icon(Icons.more_vert, size: 20, color: Colors.white),
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    if (Features.showTranslation)
                      PopupMenuItem(value: GameAction.studio, child: Text(context.t('Terjemahan offline', 'Offline translation'))),
                    PopupMenuItem(value: GameAction.rename, child: Text(context.t('Ubah judul', 'Rename'))),
                    PopupMenuItem(value: GameAction.delete, child: Text(context.t('Hapus dari pustaka', 'Remove from library'))),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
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

  Widget _poster() {
    final cover = game.cover;
    if (cover != null && File(cover).existsSync()) {
      return Image.file(File(cover), fit: BoxFit.cover, cacheWidth: 420, errorBuilder: (_, __, ___) => _fallback());
    }
    return _fallback();
  }

  /// Tanpa sampul: gradasi warna yang diturunkan dari judul, jadi tiap game punya warna sendiri.
  Widget _fallback() {
    final title = game.title.trim();
    final initial = title.isEmpty ? '?' : title[0].toUpperCase();
    final hash = title.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    final hue = (hash % 360).toDouble();
    final c1 = HSLColor.fromAHSL(1, hue, 0.50, 0.32).toColor();
    final c2 = HSLColor.fromAHSL(1, (hue + 45) % 360, 0.55, 0.18).toColor();
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c1, c2]),
      ),
      alignment: Alignment.center,
      child: Text(initial,
          style: TextStyle(fontSize: 72, fontWeight: FontWeight.w800, color: Colors.white.withAlpha(70))),
    );
  }
}
