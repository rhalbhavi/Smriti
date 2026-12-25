import 'dart:typed_data';

import 'package:exif/exif.dart';

/// Extracts metadata that is explicitly present in an imported image.
/// Missing or malformed tags stay unknown; import time is never presented as
/// the photograph's capture date.
class PhotoMetadataService {
  const PhotoMetadataService();

  Future<DateTime?> capturedAt(
    Uint8List bytes, {
    required String mediaType,
  }) async {
    if (mediaType != 'image') return null;
    try {
      final tags = await readExifFromBytes(bytes);
      for (final key in const [
        'EXIF DateTimeOriginal',
        'EXIF DateTimeDigitized',
        'Image DateTime',
      ]) {
        final raw = tags[key]?.printable.trim();
        final parsed = _parseExifDate(raw);
        if (parsed != null) return parsed;
      }
    } catch (_) {
      // Unsupported or damaged metadata is an ordinary import condition.
    }
    return null;
  }

  DateTime? _parseExifDate(String? value) {
    if (value == null) return null;
    final match = RegExp(
      r'^(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})',
    ).firstMatch(value);
    if (match == null) return null;
    return DateTime.tryParse(
      '${match[1]}-${match[2]}-${match[3]}T${match[4]}:${match[5]}:${match[6]}',
    );
  }
}
