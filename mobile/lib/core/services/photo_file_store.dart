export 'photo_file_store_stub.dart'
    if (dart.library.io) 'photo_file_store_native.dart'
    if (dart.library.js_interop) 'photo_file_store_web.dart';
