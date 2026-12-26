import 'dart:io';

import 'package:flutter_map_mbtiles/flutter_map_mbtiles.dart';
import 'package:path_provider/path_provider.dart';

import 'offline_map_source.dart';

Future<OfflineMapSource?> loadOfflineMap() async {
  final support = await getApplicationSupportDirectory();
  final maps = Directory('${support.path}/offline_maps');
  if (!await maps.exists()) return null;
  final files = await maps
      .list()
      .where(
        (file) => file is File && file.path.toLowerCase().endsWith('.mbtiles'),
      )
      .toList();
  if (files.isEmpty) return null;
  final file = files.first as File;
  final provider = MbTilesTileProvider.fromPath(path: file.path);
  return OfflineMapSource(
    provider: provider,
    name: file.uri.pathSegments.last,
    dispose: provider.dispose,
  );
}
