import 'package:flutter/services.dart';

import '../config/translate_config.dart';
import '../models/game.dart';
import 'settings_store.dart';

/// Jembatan ke fitur terjemahan bertahap di sisi Android. Status proses dan pembatalan
/// memakai StudioService yang sudah ada.
class TranslateService {
  static const _ch = MethodChannel('arupiji/translate');

  /// id atau en. Diisi oleh layar terjemahan supaya pesan dari native memakai bahasa yang sama.
  static String appLang = 'id';

  static Map<String, dynamic> _args(Game g, [Map<String, dynamic>? extra]) =>
      {'gameId': g.id, 'path': g.path, 'appLang': appLang, ...?extra};

  static Map<String, dynamic> _ai(SettingsStore s) => {
        'apiKey': TranslateConfig.apiKey,
        'baseUrl': TranslateConfig.baseUrl,
        'model': TranslateConfig.model,
        'lang': s.targetLang,
        'glossary': s.glossary,
      };

  /// Statistik per file: file, label, count, done, pend, chars.
  static Future<List<Map<String, dynamic>>> fileStats(Game g) async {
    final r = await _ch.invokeListMethod<Map>('fileStats', _args(g));
    return (r ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static Future<List<Map<String, dynamic>>> list(
      String gameId, List<String> kinds, String query, int offset, int limit,
      {bool onlyDone = false}) async {
    final r = await _ch.invokeListMethod<Map>('list', {
      'gameId': gameId,
      'kinds': kinds,
      'query': query,
      'offset': offset,
      'limit': limit,
      'onlyDone': onlyDone,
    });
    return (r ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Terjemahkan hanya file yang dipilih. [force] = terjemahkan ulang yang belum kamu edit sendiri.
  static Future<void> translateText(Game g, SettingsStore s, {required List<String> files, bool force = false}) =>
      _ch.invokeMethod('translateText', _args(g, {..._ai(s), 'files': files, 'force': force}));

  /// Terjemahkan tulisan di gambar. [files] kosong = semua gambar yang sudah dipindai.
  static Future<void> translateImages(Game g, SettingsStore s, {List<String> files = const [], bool force = false}) =>
      _ch.invokeMethod('translateImages', _args(g, {..._ai(s), 'files': files, 'force': force}));
}
