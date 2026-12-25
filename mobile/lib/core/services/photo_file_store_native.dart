import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String?> saveLocalPhoto(
  String id,
  Uint8List bytes, {
  String extension = 'jpg',
}) async {
  final root = await getApplicationSupportDirectory();
  final directory = Directory('${root.path}/smriti_photos');
  await directory.create(recursive: true);
  final file = File('${directory.path}/$id.$extension');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<Uint8List?> readLocalPhoto(String? path) async {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<void> deleteLocalPhoto(String? path) async {
  if (path == null || path.isEmpty) return;
  final file = File(path);
  if (await file.exists()) await file.delete();
}
