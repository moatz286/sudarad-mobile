import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'dictation_commands.dart';

/// Why dictation could not run (mapped to localized text by the UI).
enum DictationError { unavailable, failed }

/// Speech-to-text dictation for report drafting. Mirrors the web
/// `StudyDetails` behaviour: a transcript buffer (final text + the current
/// interim guess, which is replaced rather than appended), automatic restart
/// when the engine ends a session after a pause, and a stop after three
/// consecutive silent sessions so it never loops forever.
class DictationController extends ChangeNotifier {
  DictationController({String localeId = 'en_US'}) : _localeId = localeId;

  static const _routineErrors = {'error_no_match', 'error_speech_timeout'};

  final SpeechToText _speech = SpeechToText();

  bool _initialized = false;
  bool _listening = false;
  bool _wantListening = false; // true from Start until the user presses Stop
  bool _sessionActive = false; // guards against duplicate onStatus callbacks
  bool _gotResult = false;
  bool _disposed = false;
  int _idleRestarts = 0;
  String _final = '';
  String _interim = '';
  String _localeId;
  DictationError? _error;

  bool get listening => _listening;
  String get localeId => _localeId;
  DictationError? get error => _error;
  /// What the engine produced (final text + current interim guess), untouched.
  String get rawTranscript => '$_final $_interim'.trim();

  /// The transcript with spoken commands ("full stop", "new line") applied for
  /// the current language. Formatting happens on read, so switching language
  /// re-formats the same raw text.
  String get transcript => DictationCommands.format(rawTranscript, _localeId);

  /// 'ar' -> 'ar_SA', anything else -> 'en_US'.
  static String localeIdFor(Locale locale) =>
      locale.languageCode == 'ar' ? 'ar_SA' : 'en_US';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Switches the recognition language. If currently listening, the running
  /// session is stopped and the auto-restart picks the new locale up.
  Future<void> setLocaleId(String id) async {
    if (id == _localeId) return;
    _localeId = id;
    _notify();
    if (_listening && _sessionActive) await _speech.stop();
  }

  Future<void> toggle() => _listening ? stop() : start();

  Future<void> start() async {
    _error = null;
    if (!_initialized) {
      _initialized = await _speech.initialize(
        onStatus: _onStatus,
        onError: _onError,
      );
      if (!_initialized) {
        _error = DictationError.unavailable;
        _notify();
        return;
      }
    }
    _wantListening = true;
    _idleRestarts = 0;
    await _beginSession();
  }

  Future<void> stop() async {
    _wantListening = false;
    await _speech.stop();
    _listening = false;
    _commitInterim();
    _notify();
  }

  void clear() {
    _final = '';
    _interim = '';
    _error = null;
    _notify();
  }

  Future<void> _beginSession() async {
    if (_disposed || !_wantListening) return;
    _gotResult = false;
    _sessionActive = true;
    _listening = true;
    _notify();
    try {
      await _speech.listen(
  onResult: _onResult,
  listenOptions: SpeechListenOptions(
    localeId: _localeId,
    listenFor: const Duration(seconds: 60),
    pauseFor: const Duration(seconds: 4),
    partialResults: true,
    listenMode: ListenMode.dictation,
    cancelOnError: false,
  ),
);
    } catch (_) {
      _fail();
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    _gotResult = true;
    _idleRestarts = 0;
    final text = r.recognizedWords.trim();
    if (r.finalResult) {
      if (text.isNotEmpty) _final = '$_final $text'.trim();
      _interim = '';
    } else {
      _interim = text; // replaced on every update, never appended
    }
    _notify();
  }

  void _onStatus(String status) {
    if (status != 'done' && status != 'notListening') return;
    if (!_sessionActive) return;
    _sessionActive = false;
    _commitInterim();

    _idleRestarts = _gotResult ? 0 : _idleRestarts + 1;
    if (_idleRestarts >= 3) _wantListening = false; // user walked away

    if (_wantListening) {
      Future.delayed(const Duration(milliseconds: 300), _beginSession);
      return;
    }
    _listening = false;
    _notify();
  }

  void _onError(SpeechRecognitionError e) {
    if (_routineErrors.contains(e.errorMsg)) return; // _onStatus handles it
    _fail();
  }

  void _fail() {
    _wantListening = false;
    _sessionActive = false;
    _listening = false;
    _error = DictationError.failed;
    _notify();
  }

  // Keep unfinished interim text if the engine stops before finalizing it.
  void _commitInterim() {
    if (_interim.isEmpty) return;
    _final = '$_final $_interim'.trim();
    _interim = '';
  }

  @override
  void dispose() {
    _disposed = true;
    _wantListening = false;
    _speech.cancel();
    super.dispose();
  }
}
