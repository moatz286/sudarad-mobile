import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

enum LogLevel { debug, info, warn, error }

/// File-based rotating logger, written to the app's documents directory.
/// Net-new — this app previously only had ad hoc `debugPrint` calls with no
/// persistent log. Used to auto-attach recent diagnostics to new support
/// tickets via [getRecentLogs].
///
/// Rotates at ~1MB: when the active log exceeds the limit it's renamed to
/// `sudarad.log.1` (overwriting any previous one) and a fresh `sudarad.log`
/// is started, so at most 2 files (current + 1 backup) ever exist.
class LogService {
  LogService._();
  static final LogService instance = LogService._();

  static const _maxBytes = 1 * 1024 * 1024;
  static const _fileName = 'sudarad.log';
  static const _backupFileName = 'sudarad.log.1';

  File? _file;

  Future<File> _getFile() async {
    if (_file != null) return _file!;
    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/$_fileName');
    if (!await _file!.exists()) {
      await _file!.create(recursive: true);
    }
    return _file!;
  }

  Future<void> _rotateIfNeeded(File file) async {
    try {
      final stat = await file.stat();
      if (stat.size < _maxBytes) return;
      final dir = await getApplicationDocumentsDirectory();
      final backup = File('${dir.path}/$_backupFileName');
      if (await backup.exists()) await backup.delete();
      await file.rename(backup.path);
      _file = File('${dir.path}/$_fileName');
      await _file!.create(recursive: true);
    } catch (e) {
      debugPrint('LogService: rotation failed ($e)');
    }
  }

  String _levelLabel(LogLevel level) {
    switch (level) {
      case LogLevel.debug: return 'DEBUG';
      case LogLevel.info: return 'INFO';
      case LogLevel.warn: return 'WARN';
      case LogLevel.error: return 'ERROR';
    }
  }

  /// Appends a line: `[TIMESTAMP] [LEVEL] [SCREEN] message`. Never throws —
  /// a logging failure must never crash the feature that triggered it.
  Future<void> log(LogLevel level, String screen, String message) async {
    try {
      final file = await _getFile();
      await _rotateIfNeeded(file);
      final line = '[${DateTime.now().toIso8601String()}] [${_levelLabel(level)}] [$screen] $message\n';
      await file.writeAsString(line, mode: FileMode.append, flush: false);
    } catch (e) {
      debugPrint('LogService: write failed ($e)');
    }
  }

  /// Convenience wrappers around [log] for each level.
  void debug(String screen, String message) => log(LogLevel.debug, screen, message);
  void info(String screen, String message) => log(LogLevel.info, screen, message);
  void warn(String screen, String message) => log(LogLevel.warn, screen, message);
  void error(String screen, String message) => log(LogLevel.error, screen, message);

  /// Logs an API failure, called from [DioClient]'s error interceptor.
  void apiError(String url, int? status, String message) =>
      log(LogLevel.error, 'API', 'status=$status url=$url message=$message');

  /// Logs one DICOM instance arriving via the native listener.
  void dicomReceived(String studyUid, String fileName) =>
      log(LogLevel.info, 'DICOM', 'received studyUID=$studyUid file=$fileName');

  /// Logs an upload attempt being retried (e.g. after a transient network
  /// failure), so retry storms are visible in diagnostics.
  void uploadRetry(String fileName, String reason) =>
      log(LogLevel.warn, 'Upload', 'retry file=$fileName reason=$reason');

  /// Logs a route change, called from the router's navigation observer.
  void navigation(String route) => log(LogLevel.debug, 'Nav', 'route changed to $route');

  /// Logs app launch with the current app version, called once at startup.
  void appStart(String version) => log(LogLevel.info, 'App', 'started, version=$version');

  /// Returns the last [lines] lines from the current log (falls back to the
  /// backup file if the current one is shorter than requested), used by
  /// CreateTicketScreen to auto-attach recent diagnostics.
  Future<String> getRecentLogs({int lines = 50}) async {
    try {
      final file = await _getFile();
      var content = await file.exists() ? await file.readAsString() : '';
      var allLines = content.split('\n').where((l) => l.isNotEmpty).toList();

      if (allLines.length < lines) {
        final dir = await getApplicationDocumentsDirectory();
        final backup = File('${dir.path}/$_backupFileName');
        if (await backup.exists()) {
          final backupContent = await backup.readAsString();
          final backupLines = backupContent.split('\n').where((l) => l.isNotEmpty).toList();
          allLines = [...backupLines, ...allLines];
        }
      }

      final tail = allLines.length > lines ? allLines.sublist(allLines.length - lines) : allLines;
      return tail.join('\n');
    } catch (e) {
      return 'Log unavailable: $e';
    }
  }
}
