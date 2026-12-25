import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<({int? ramBytes, int? freeStorageBytes})>
inspectBrowserCapacity() async {
  try {
    final gigabytes = web.window.navigator.deviceMemory;
    final ramBytes = gigabytes.isFinite && gigabytes > 0
        ? (gigabytes * 1024 * 1024 * 1024).round()
        : null;
    final storage = await web.window.navigator.storage.estimate().toDart;
    final freeStorageBytes = (storage.quota - storage.usage)
        .clamp(0, 1 << 62)
        .toInt();
    return (ramBytes: ramBytes, freeStorageBytes: freeStorageBytes);
  } catch (_) {
    return (ramBytes: null, freeStorageBytes: null);
  }
}
