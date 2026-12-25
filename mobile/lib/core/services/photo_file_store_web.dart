import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

web.IDBDatabase? _database;

Future<web.IDBDatabase> _openDatabase() async {
  final current = _database;
  if (current != null) return current;
  final factory = web.window.indexedDB;
  final request = factory.open('smriti-private-media', 1);
  request.onupgradeneeded = ((web.Event _) {
    final database = request.result as web.IDBDatabase;
    if (!database.objectStoreNames.contains('photos')) {
      database.createObjectStore('photos');
    }
  }).toJS;
  final result = await _awaitRequest(request);
  return _database = result as web.IDBDatabase;
}

Future<JSAny?> _awaitRequest(web.IDBRequest request) {
  final completer = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) {
    if (!completer.isCompleted) completer.complete(request.result);
  }).toJS;
  request.onerror = ((web.Event _) {
    if (!completer.isCompleted) {
      completer.completeError(StateError('IndexedDB request failed.'));
    }
  }).toJS;
  return completer.future;
}

Future<String?> saveLocalPhoto(
  String id,
  Uint8List bytes, {
  String extension = 'jpg',
}) async {
  try {
    final database = await _openDatabase();
    final store = database
        .transaction('photos'.toJS, 'readwrite')
        .objectStore('photos');
    final key = '$id.$extension';
    await _awaitRequest(store.put(bytes.toJS, key.toJS));
    return 'indexeddb:$key';
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> readLocalPhoto(String? path) async {
  if (path == null || !path.startsWith('indexeddb:')) return null;
  try {
    final database = await _openDatabase();
    final result = await _awaitRequest(
      database
          .transaction('photos'.toJS, 'readonly')
          .objectStore('photos')
          .get(path.substring('indexeddb:'.length).toJS),
    );
    if (result == null) return null;
    return (result as JSUint8Array).toDart;
  } catch (_) {
    return null;
  }
}

Future<void> deleteLocalPhoto(String? path) async {
  if (path == null || !path.startsWith('indexeddb:')) return;
  try {
    final database = await _openDatabase();
    await _awaitRequest(
      database
          .transaction('photos'.toJS, 'readwrite')
          .objectStore('photos')
          .delete(path.substring('indexeddb:'.length).toJS),
    );
  } catch (_) {}
}
