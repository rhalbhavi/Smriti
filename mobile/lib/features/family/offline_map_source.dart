import 'package:flutter_map/flutter_map.dart';

class OfflineMapSource {
  const OfflineMapSource({
    required this.provider,
    required this.name,
    required this.dispose,
  });

  final TileProvider provider;
  final String name;
  final void Function() dispose;
}
