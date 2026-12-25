import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'web_tts_stub.dart' if (dart.library.js_interop) 'web_tts.dart'
    as web_tts;

abstract class TtsPlayer {
  void setHandlers({
    VoidCallback? onComplete,
    VoidCallback? onCancel,
    VoidCallback? onError,
  });

  Future<void> setLanguage(String languageCode);
  Future<void> setSpeechRate(double rate);
  Future<void> speak(String text);
  Future<void> stop();
  void dispose();
}

class OfflineTtsPlayer implements TtsPlayer {
  OfflineTtsPlayer() {
    if (!kIsWeb) {
      final tts = FlutterTts();
      tts.setCompletionHandler(() => _onComplete?.call());
      tts.setCancelHandler(() => _onCancel?.call());
      tts.setErrorHandler((_) => _onError?.call());
      _tts = tts;
    }
  }

  FlutterTts? _tts;
  VoidCallback? _onComplete;
  VoidCallback? _onCancel;
  VoidCallback? _onError;
  String? _languageCode;
  double _speechRate = 0.5;
  String? lastError;

  @override
  void setHandlers({
    VoidCallback? onComplete,
    VoidCallback? onCancel,
    VoidCallback? onError,
  }) {
    _onComplete = onComplete;
    _onCancel = onCancel;
    _onError = onError;
  }

  @override
  Future<void> setLanguage(String languageCode) async {
    _languageCode = languageCode;
    if (kIsWeb) return;
    try {
      await _tts?.setLanguage(languageCode);
    } on MissingPluginException {
      // No native/web TTS channel registered in headless unit tests.
    } catch (_) {
      // Keep default voice if locale voice is unavailable offline.
    }
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.25, 0.8).toDouble();
    if (kIsWeb) return;
    try {
      await _tts?.setSpeechRate(_speechRate);
    } on MissingPluginException {
      // No native TTS channel registered in headless unit tests.
    } catch (_) {}
  }

  @override
  Future<void> speak(String text) async {
    lastError = null;
    if (kIsWeb) {
      web_tts.speak(
        text,
        languageCode: _languageCode,
        rate: _speechRate,
        onComplete: _onComplete,
        onError: () {
          lastError = 'Speech playback is not available in this browser view.';
          _onError?.call();
        },
      );
      return;
    }
    try {
      await _tts?.speak(text);
    } on MissingPluginException {
      // No native/web TTS channel registered in headless unit tests.
    } catch (_) {
      _onError?.call();
    }
  }

  @override
  Future<void> stop() async {
    if (kIsWeb) {
      web_tts.stop();
      return;
    }
    try {
      await _tts?.stop();
    } on MissingPluginException {
      // No native/web TTS channel registered in headless unit tests.
    } catch (_) {
      // Ignore stop errors when engine is already idle.
    }
  }

  @override
  void dispose() {
    _onComplete = null;
    _onCancel = null;
    _onError = null;
    if (kIsWeb) {
      web_tts.stop();
    } else {
      _tts?.stop();
    }
  }
}
