import 'package:flutter/services.dart';

class IncomingShareService {
  static const _channel = MethodChannel('smriti/incoming_share');

  Future<void> initialize(ValueChanged<String> onSharedText) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incomingShare' && call.arguments is String) {
        onSharedText(call.arguments as String);
      }
    });
    try {
      final initial =
          await _channel.invokeMethod<String>('getInitialSharedText');
      if (initial != null && initial.isNotEmpty) onSharedText(initial);
    } on MissingPluginException {
      // iOS and web use the Music screen's paste-link import control.
    } on PlatformException {
      // Keep the app available if native share handling is unavailable.
    }
  }
}
