import 'dart:convert';
import 'dart:typed_data';

import 'package:face_detection_tflite/face_detection_tflite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Runs face detection and identity grouping on this device only.
///
/// Face embeddings are biometric data. They are written only after explicit
/// opt-in and are kept in the account's encrypted secure-storage namespace.
class FaceGroupingService {
  FaceGroupingService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _uuid = Uuid();
  static const _modelRevision = 'intel0095-float32-v1';
  static const _matchThreshold = 0.40;
  static const _ambiguousMargin = 0.06;
  final FlutterSecureStorage _storage;
  FaceDetector? _detector;
  final Map<String, FaceGroupRecord> _groups = {};
  final Set<String> _processedPhotoIds = {};
  String? _loadedOwner;

  static String _key(String ownerId) => 'smriti.face-groups.v1.$ownerId';

  Future<bool> isEnabled(String ownerId) async =>
      await _storage.read(key: '${_key(ownerId)}.enabled') == 'true';

  Future<void> enable(String ownerId) async {
    await _storage.write(key: '${_key(ownerId)}.enabled', value: 'true');
    await _load(ownerId);
  }

  Future<void> migrateGuestDataTo(String ownerId) async {
    if (!await isEnabled('local')) return;
    final raw = await _storage.read(key: _key('local'));
    if (raw == null || raw.isEmpty) return;
    await _storage.write(key: '${_key(ownerId)}.enabled', value: 'true');
    await _storage.write(key: _key(ownerId), value: raw);
  }

  Future<void> disableAndClear(String ownerId) async {
    await _detector?.dispose();
    _detector = null;
    _groups.clear();
    _processedPhotoIds.clear();
    _loadedOwner = null;
    await _storage.delete(key: '${_key(ownerId)}.enabled');
    await _storage.delete(key: _key(ownerId));
  }

  Future<List<FaceGroupRecord>> groups(String ownerId) async {
    await _load(ownerId);
    return _groups.values.map((group) => group.copy()).toList();
  }

  Future<void> analyzePhoto({
    required String ownerId,
    required String photoId,
    required Uint8List bytes,
  }) async {
    if (!await isEnabled(ownerId)) return;
    await _load(ownerId);
    if (_processedPhotoIds.contains(photoId)) return;

    final detector = _detector ??= await FaceDetector.create(
      minScore: 0.8,
      minFaceSize: 0.12,
      models: FaceModels.bundledThenDownload(
        allowedModels: {
          'face_detection_back.tflite',
          'face_landmark.tflite',
          'intel0095_float32.tflite',
        },
      ),
    );
    final faces = await detector.detectFacesFromBytes(
      bytes,
      mode: FaceDetectionMode.standard,
    );
    for (final face in faces) {
      try {
        final embedding = await detector.getFaceEmbedding(face, bytes);
        _assignEmbedding(photoId, embedding);
      } on Object {
        // A low-quality or unaligned face stays unresolved for a later scan.
      }
    }
    _processedPhotoIds.add(photoId);
    await _save(ownerId);
  }

  Future<void> identify({
    required String ownerId,
    required String groupId,
    required String name,
    String? relationship,
  }) async {
    await _load(ownerId);
    final group = _groups[groupId];
    final trimmedName = name.trim();
    if (group == null || trimmedName.isEmpty) return;
    final existing = _groups.values
        .where(
          (value) =>
              value.id != groupId &&
              value.displayName?.toLowerCase() == trimmedName.toLowerCase(),
        )
        .firstOrNull;
    if (existing != null) {
      existing.photoIds.addAll(group.photoIds);
      for (final sample in group.embeddings) {
        if (existing.embeddings.length < 5) existing.embeddings.add(sample);
      }
      _groups.remove(groupId);
      existing.relationship = relationship?.trim().isEmpty == true
          ? existing.relationship
          : relationship?.trim() ?? existing.relationship;
      existing.identifiedAt = DateTime.now().toUtc();
      await _save(ownerId);
      return;
    }
    group.displayName = trimmedName;
    group.relationship = relationship?.trim().isEmpty == true
        ? null
        : relationship?.trim();
    group.identifiedAt = DateTime.now().toUtc();
    group.deferredUntil = null;
    await _save(ownerId);
  }

  Future<void> defer({required String ownerId, required String groupId}) async {
    await _load(ownerId);
    final group = _groups[groupId];
    if (group == null) return;
    group.deferredUntil = DateTime.now().toUtc().add(const Duration(days: 7));
    await _save(ownerId);
  }

  void _assignEmbedding(String photoId, List<double> embedding) {
    final ranked =
        _groups.values
            .where((group) => group.embeddings.isNotEmpty)
            .map(
              (group) => (
                group: group,
                score: group.embeddings
                    .map((sample) => _compare(sample, embedding))
                    .reduce((a, b) => a > b ? a : b),
              ),
            )
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));

    final top = ranked.firstOrNull;
    final second = ranked.length > 1 ? ranked[1] : null;
    // Leave close matches separate instead of risking an identity merge.
    if (top == null ||
        top.score < _matchThreshold ||
        second != null && top.score - second.score < _ambiguousMargin) {
      final id = _uuid.v4();
      _groups[id] = FaceGroupRecord(
        id: id,
        photoIds: {photoId},
        embeddings: [embedding],
        modelRevision: _modelRevision,
      );
      return;
    }

    final group = top.group;
    group.photoIds.add(photoId);
    // Keep only a small, diverse local exemplar set.
    if (group.embeddings.length < 5 &&
        group.embeddings.every(
          (sample) => _compare(sample, embedding) < 0.93,
        )) {
      group.embeddings.add(embedding);
    }
  }

  double _compare(List<double> first, List<double> second) =>
      FaceDetector.compareFaces(
        Float32List.fromList(first),
        Float32List.fromList(second),
      );

  Future<void> _load(String ownerId) async {
    if (_loadedOwner == ownerId) return;
    _groups.clear();
    _processedPhotoIds.clear();
    final raw = await _storage.read(key: _key(ownerId));
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        final List<dynamic> rawGroups;
        if (decoded is List) {
          // Migrate the prototype's earlier storage representation.
          rawGroups = decoded;
        } else {
          final data = Map<String, Object?>.from(decoded as Map);
          _processedPhotoIds.addAll(
            (data['processed_photo_ids'] as List? ?? const []).cast<String>(),
          );
          rawGroups = data['groups'] as List? ?? const [];
        }
        for (final value in rawGroups) {
          final group = FaceGroupRecord.fromJson(
            Map<String, Object?>.from(value as Map),
          );
          _groups[group.id] = group;
        }
      } on Object {
        _groups.clear();
      }
    }
    _loadedOwner = ownerId;
  }

  Future<void> _save(String ownerId) async {
    await _storage.write(
      key: _key(ownerId),
      value: jsonEncode({
        'processed_photo_ids': _processedPhotoIds.toList(),
        'groups': _groups.values.map((group) => group.toJson()).toList(),
      }),
    );
  }
}

class FaceGroupRecord {
  FaceGroupRecord({
    required this.id,
    required this.photoIds,
    required this.embeddings,
    required this.modelRevision,
    this.displayName,
    this.relationship,
    this.identifiedAt,
    this.deferredUntil,
  });

  final String id;
  final Set<String> photoIds;
  final List<List<double>> embeddings;
  final String modelRevision;
  String? displayName;
  String? relationship;
  DateTime? identifiedAt;
  DateTime? deferredUntil;

  FaceGroupRecord copy() => FaceGroupRecord(
    id: id,
    photoIds: {...photoIds},
    embeddings: embeddings.map((value) => [...value]).toList(),
    modelRevision: modelRevision,
    displayName: displayName,
    relationship: relationship,
    identifiedAt: identifiedAt,
    deferredUntil: deferredUntil,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'photo_ids': photoIds.toList(),
    'embeddings': embeddings,
    'model_revision': modelRevision,
    'display_name': displayName,
    'relationship': relationship,
    'identified_at': identifiedAt?.toIso8601String(),
    'deferred_until': deferredUntil?.toIso8601String(),
  };

  factory FaceGroupRecord.fromJson(
    Map<String, Object?> json,
  ) => FaceGroupRecord(
    id: json['id'] as String,
    photoIds: (json['photo_ids'] as List? ?? const []).cast<String>().toSet(),
    embeddings: (json['embeddings'] as List? ?? const [])
        .map(
          (value) =>
              (value as List).cast<num>().map((n) => n.toDouble()).toList(),
        )
        .toList(),
    modelRevision: json['model_revision'] as String? ?? 'intel0095-float32-v1',
    displayName: json['display_name'] as String?,
    relationship: json['relationship'] as String?,
    identifiedAt: DateTime.tryParse(json['identified_at'] as String? ?? ''),
    deferredUntil: DateTime.tryParse(json['deferred_until'] as String? ?? ''),
  );
}
