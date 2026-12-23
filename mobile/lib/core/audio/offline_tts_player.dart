import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'web_tts_stub.dart' if (dart.library.html) 'web_tts.dart' as web_tts;

abstract class TtsPlayer {
  void setHandlers({
    VoidCallback? onComplete,
    VoidCallback? onCancel,
    VoidCallback? onError,
  });

  Future<void> setLanguage(String languageCode);
  Future<void> speak(String text);
  Future<void> stop();
  void dispose();
}

class OfflineTtsPlayer implements TtsPlayer {
  OfflineTtsPlayer() {
    _tts = FlutterTts();
    _tts.setCompletionHandler(() => _onComplete?.call());
    _tts.setCancelHandler(() => _onCancel?.call());
    _tts.setErrorHandler((_) => _onError?.call());
  }

  late final FlutterTts _tts;
  VoidCallback? _onComplete;
  VoidCallback? _onCancel;
  VoidCallback? _onError;
  String? _languageCode;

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
      await _tts.setLanguage(languageCode);
    } on MissingPluginException {
      // No native/web TTS channel registered in headless unit tests.
    } catch (_) {
      // Keep default voice if locale voice is unavailable offline.
    }
  }

  @override
  Future<void> speak(String text) async {
    if (kIsWeb) {
      web_tts.speak(
        text,
        languageCode: _languageCode,
        onComplete: _onComplete,
        onError: _onError,
      );
      return;
    }
    try {
      await _tts.speak(text);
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
      await _tts.stop();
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
      _tts.stop();
    }
  }
}
