import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

web.SpeechSynthesisUtterance? _activeUtterance;

void speak(
  String text, {
  String? languageCode,
  VoidCallback? onComplete,
  VoidCallback? onError,
}) {
  try {
    if (text.trim().isEmpty) {
      onError?.call();
      return;
    }
    final synthesis = web.window.speechSynthesis;
    synthesis.cancel();
    synthesis.resume();

    final utterance = web.SpeechSynthesisUtterance(text);
    _activeUtterance = utterance;
    if (languageCode != null && languageCode.isNotEmpty) {
      utterance.lang = languageCode;
    }
    utterance.rate = 0.95;
    utterance.volume = 1;
    utterance.addEventListener(
      'end',
      ((web.Event _) {
        _activeUtterance = null;
        onComplete?.call();
      }).toJS,
    );
    utterance.addEventListener(
      'error',
      ((web.Event _) {
        _activeUtterance = null;
        onError?.call();
      }).toJS,
    );
    synthesis.speak(_activeUtterance!);
    synthesis.resume();
  } catch (_) {
    _activeUtterance = null;
    onError?.call();
  }
}

void stop() {
  try {
    web.window.speechSynthesis.cancel();
  } catch (_) {
    // Speech synthesis may be unavailable in this browser.
  } finally {
    _activeUtterance = null;
  }
}
