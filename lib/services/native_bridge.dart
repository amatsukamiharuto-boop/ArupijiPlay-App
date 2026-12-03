import 'package:flutter/services.dart';
import '../config/features.dart';
import '../models/game.dart';
import 'settings_store.dart';

class NativeBridge {
  static const _ch = MethodChannel('arupiji/native');

  /// Buka picker folder, salin game ke penyimpanan app, balikin metadata.
  /// Null kalau pengguna membatalkan.
  static Future<Map<String, dynamic>?> importGame({bool link = false}) async {
    final r = await _ch.invokeMapMethod<String, dynamic>('importGame', {'link': link});
    return r;
  }

  /// Kemajuan penyalinan: running, phase, doneBytes, totalBytes, doneFiles, totalFiles, current.
  static Future<Map<String, dynamic>> importStatus() async =>
      await _ch.invokeMapMethod<String, dynamic>('importStatus') ?? {};

  static Future<void> importCancel() => _ch.invokeMethod('importCancel');

  static Future<bool> hasAllFilesAccess() async =>
      (await _ch.invokeMethod<bool>('hasAllFiles')) ?? false;

  static Future<void> requestAllFilesAccess() => _ch.invokeMethod('requestAllFiles');

  /// Hapus sisa salinan game yang gagal atau dibatalkan.
  static Future<void> cleanOrphans(List<String> keep) async {
    try {
      await _ch.invokeMethod('cleanOrphans', {'keep': keep});
    } catch (_) {}
  }

  static Future<void> launchGame(Game g, SettingsStore s) {
    return _ch.invokeMethod('launchGame', {
      'id': g.id,
      'title': g.title,
      'path': g.path,
      'apiKey': s.apiKey,
      'baseUrl': s.baseUrl,
      'model': s.model,
      'lang': s.targetLang,
      'glossary': s.glossary,
      // terjemahan langsung dan debug disembunyikan dulu
      'translate': Features.showLiveTranslation && s.autoTranslate,
      'debug': Features.showDebug && s.debug,
      // semua ini diatur dari halaman Pengaturan
      'gamepad': s.gamepad,
      'opacity': s.opacity,
      'cursor': s.cursorMode,
      'cursorSpeed': s.cursorSpeed,
      'cheat': s.cheat,
      'fps': s.fps,
      'btnScale': s.btnScale,
      'appLang': s.appLang,
      'controlMode': s.controlMode,
      'resetControls': s.resetControls,
    });
  }

  static Future<void> deleteGameFiles(String path) =>
      _ch.invokeMethod('deleteGame', {'path': path});

  // ---- log debug ----

  static Future<void> debugLog(String level, String tag, String msg) async {
    try {
      await _ch.invokeMethod('debugLog', {'level': level, 'tag': tag, 'msg': msg});
    } catch (_) {}
  }

  static Future<String> debugRead() async {
    try {
      return (await _ch.invokeMethod<String>('debugRead')) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> debugClear() async {
    try {
      await _ch.invokeMethod('debugClear');
    } catch (_) {}
  }
}
