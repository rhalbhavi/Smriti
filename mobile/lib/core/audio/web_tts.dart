import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

web.SpeechSynthesisUtterance? _activeUtterance;
int _utteranceSeq = 0;

web.SpeechSynthesisVoice? _matchVoice(
  web.SpeechSynthesis synthesis,
  String? languageCode,
) {
  final voices = synthesis.getVoices().toDart;
  if (voices.isEmpty) return null;
  if (languageCode != null && languageCode.isNotEmpty) {
    final normalized = languageCode.toLowerCase();
    for (final voice in voices) {
      if (voice.lang.toLowerCase() == normalized) return voice;
    }
    final prefix = normalized.split('-').first;
    for (final voice in voices) {
      final voiceLang = voice.lang.toLowerCase();
      if (voiceLang == prefix || voiceLang.startsWith('$prefix-')) {
        return voice;
      }
    }
  }
  return null;
}

void speak(
  String text, {
  String? languageCode,
  double rate = 0.5,
  VoidCallback? onComplete,
  VoidCallback? onError,
}) {
  final seq = ++_utteranceSeq;
  try {
    if (text.trim().isEmpty) {
      onError?.call();
      return;
    }
    final synthesis = web.window.speechSynthesis;
    final wasActive = synthesis.speaking || synthesis.pending;
    if (wasActive) {
      synthesis.cancel();
    }
    if (synthesis.paused) {
      synthesis.resume();
    }

    final utterance = web.SpeechSynthesisUtterance(text);
    _activeUtterance = utterance;

    final voice = _matchVoice(synthesis, languageCode);
    if (voice != null) {
      utterance.voice = voice;
      utterance.lang = voice.lang;
    } else if (languageCode != null && languageCode.contains('-')) {
      utterance.lang = languageCode;
    }
    utterance.rate = (rate * 1.9).clamp(0.475, 1.52).toDouble();
    utterance.volume = 1;
    utterance.addEventListener(
      'end',
      ((web.Event _) {
        if (seq != _utteranceSeq) return;
        _activeUtterance = null;
        onComplete?.call();
      }).toJS,
    );
    utterance.addEventListener(
      'error',
      ((web.Event event) {
        if (seq != _utteranceSeq) return;
        if (kDebugMode) {
          var reason = event.type;
          try {
            if (event.isA<web.SpeechSynthesisErrorEvent>()) {
              reason = (event as web.SpeechSynthesisErrorEvent).error;
            }
          } catch (_) {}
          debugPrint('web_tts error: $reason');
        }
        _activeUtterance = null;
        onError?.call();
      }).toJS,
    );
    synthesis.speak(_activeUtterance!);
    if (synthesis.paused) {
      synthesis.resume();
    }
  } catch (error) {
    if (kDebugMode) {
      debugPrint('web_tts speak failed: $error');
    }
    if (seq == _utteranceSeq) {
      _activeUtterance = null;
      onError?.call();
    }
  }
}

void stop() {
  _utteranceSeq++;
  try {
    final synthesis = web.window.speechSynthesis;
    if (synthesis.speaking || synthesis.pending || synthesis.paused) {
      synthesis.cancel();
    }
  } catch (_) {
    // Speech synthesis may be unavailable in this browser.
  } finally {
    _activeUtterance = null;
  }
}
