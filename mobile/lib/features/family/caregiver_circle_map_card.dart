import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_mbtiles/flutter_map_mbtiles.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/services/family_circle_service.dart';

/// Caregiver-only map surface. It renders only locally installed MBTiles;
/// there is deliberately no public tile-server fallback.
class CaregiverCircleMapCard extends StatefulWidget {
  const CaregiverCircleMapCard({
    super.key,
    required this.people,
    required this.locations,
    required this.onRefresh,
  });
  final List<CaregiverConnection> people;
  final List<Map<String, dynamic>> locations;
  final Future<void> Function() onRefresh;

  @override
  State<CaregiverCircleMapCard> createState() => _CaregiverCircleMapCardState();
}

class _CaregiverCircleMapCardState extends State<CaregiverCircleMapCard> {
  final _controller = MapController();
  MbTilesTileProvider? _provider;
  String? _mapName;
  String? _selectedCircleId;

  @override
  void initState() {
    super.initState();
    _loadOfflineMap();
  }

  @override
  void dispose() {
    _provider?.dispose();
    super.dispose();
  }

  Future<void> _loadOfflineMap() async {
    if (kIsWeb) return;
    try {
      final support = await getApplicationSupportDirectory();
      final maps = Directory('${support.path}/offline_maps');
      if (!await maps.exists()) return;
      final files = await maps
          .list()
          .where((file) => file.path.toLowerCase().endsWith('.mbtiles'))
          .toList();
      if (files.isEmpty || !mounted) return;
      final file = files.first;
      final provider = MbTilesTileProvider.fromPath(path: file.path);
      setState(() {
        _provider = provider;
        _mapName = file.uri.pathSegments.last;
      });
    } catch (_) {
      // No installed map package is a supported empty state.
    }
  }

  @override
  Widget build(BuildContext context) {
    final circleIds = widget.people
        .where((p) => !p.isRecipient && p.status == 'active')
        .map((p) => p.circleId)
        .toSet()
        .toList();
    final circles = <String, String>{
      for (var i = 0; i < circleIds.length; i++)
        circleIds[i]: circleIds.length == 1
            ? 'Family Circle'
            : 'Family Circle ${i + 1}',
    };
    _selectedCircleId ??= circles.keys.firstOrNull;
    if (_selectedCircleId != null && !circles.containsKey(_selectedCircleId)) {
      _selectedCircleId = circles.keys.firstOrNull;
    }
    final selectedPeople = widget.people.where(
      (p) =>
          !p.isRecipient &&
          p.status == 'active' &&
          p.circleId == _selectedCircleId,
    );
    final enabled = selectedPeople
        .where((p) => !p.isRecipient && p.status == 'active' && p.shareLocation)
        .toList();
    final available =
        <({CaregiverConnection person, LatLng point, DateTime? updated})>[];
    for (final person in enabled) {
      final rows = widget.locations.where(
        (row) => row['recipient_id'] == person.personId,
      );
      if (rows.isEmpty) continue;
      final row = rows.first;
      final lat = (row['latitude'] as num?)?.toDouble();
      final lon = (row['longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) continue;
      available.add((
        person: person,
        point: LatLng(lat, lon),
        updated: DateTime.tryParse(
          row['updated_at'] as String? ?? '',
        )?.toLocal(),
      ));
    }
    final center = available.isEmpty
        ? const LatLng(20.5937, 78.9629)
        : available.first.point;

    return Card(
      margin: const EdgeInsets.only(top: 14, bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
            child: Row(
              children: [
                const Icon(Icons.map_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Circle Map',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (circles.isEmpty)
                        const Text('No accepted Circle connections')
                      else
                        DropdownButton<String>(
                          value: _selectedCircleId,
                          underline: const SizedBox.shrink(),
                          isDense: true,
                          items: circles.entries
                              .map(
                                (entry) => DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                              )
                              .toList(),
                          onChanged: (value) =>
                              setState(() => _selectedCircleId = value),
                        ),
                      Text(
                        _provider == null
                            ? 'Offline map data unavailable'
                            : 'Offline map · $_mapName',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh shared locations',
                  onPressed: widget.onRefresh,
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: 'Fit Circle members',
                  onPressed: available.isEmpty
                      ? null
                      : () => _controller.move(center, 12),
                  icon: const Icon(Icons.fit_screen),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 260,
            child: _provider == null
                ? ColoredBox(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          kIsWeb
                              ? 'Offline MBTiles maps are not supported in the browser. Shared coordinates remain available below.'
                              : 'Add an authorised .mbtiles regional map package to app storage/offline_maps to view the map offline.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  )
                : FlutterMap(
                    mapController: _controller,
                    options: MapOptions(
                      initialCenter: center,
                      initialZoom: 10,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all,
                      ),
                    ),
                    children: [
                      TileLayer(
                        tileProvider: _provider!,
                        userAgentPackageName: 'app.smriti.mobile',
                      ),
                      MarkerLayer(
                        markers: available
                            .map(
                              (entry) => Marker(
                                point: entry.point,
                                width: 44,
                                height: 52,
                                child: Tooltip(
                                  message: entry.person.displayName,
                                  child: const Icon(
                                    Icons.location_pin,
                                    size: 42,
                                    color: Colors.red,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      SafeArea(
                        child: ExpandableAttributionLayer(
                          expandedBuilder: (_) =>
                              const Text('© OpenStreetMap contributors'),
                        ),
                      ),
                    ],
                  ),
          ),
          if (selectedPeople.isEmpty)
            const ListTile(
              leading: Icon(Icons.people_outline),
              title: Text('No Circle members are available.'),
            )
          else if (available.isEmpty)
            const ListTile(
              leading: Icon(Icons.location_off_outlined),
              title: Text('No shared locations available'),
              subtitle: Text(
                'Only Circle members who enabled location sharing appear here.',
              ),
            )
          else
            ...available.map((entry) {
              final age = entry.updated == null
                  ? 'Update time unavailable'
                  : 'Last update ${_time(entry.updated!)}';
              final stale =
                  entry.updated == null ||
                  DateTime.now().difference(entry.updated!).inMinutes >= 15;
              final locationRow = widget.locations.firstWhere(
                (row) => row['recipient_id'] == entry.person.personId,
              );
              final accuracy = (locationRow['accuracy_meters'] as num?)
                  ?.round();
              return ListTile(
                leading: Icon(
                  stale ? Icons.location_searching : Icons.location_on_outlined,
                ),
                title: Text(entry.person.displayName),
                subtitle: Text(
                  '$age${stale ? ' · May be outdated' : ''}${accuracy == null ? '' : ' · ±$accuracy m'} · ${entry.point.latitude.toStringAsFixed(5)}, ${entry.point.longitude.toStringAsFixed(5)}',
                ),
                trailing: IconButton(
                  tooltip: 'Centre map on ${entry.person.displayName}',
                  icon: const Icon(Icons.center_focus_strong),
                  onPressed: _provider == null
                      ? null
                      : () => _controller.move(entry.point, 14),
                ),
              );
            }),
        ],
      ),
    );
  }

  String _time(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}
