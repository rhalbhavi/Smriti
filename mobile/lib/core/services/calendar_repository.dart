import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/supabase_runtime.dart';
import '../models/calendar_event.dart';

class CalendarRepository {
  CalendarRepository({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static const _uuid = Uuid();
  final FlutterSecureStorage _storage;
  final Map<String, String> _fallback = {};
  SupabaseClient? get _client => SupabaseRuntime.client;
  String get _owner => _client?.auth.currentUser?.id ?? 'local';
  String get _key => 'smriti.calendar.v1.$_owner';
  String get _deletedKey => '$_key.deleted';
  String get _conflictKey => '$_key.conflicts';
  List<CalendarEventConflict> conflicts = [];

  Future<List<CalendarEvent>> load() async {
    final deleted = await _readDeleted();
    conflicts = await _readConflicts();
    final local = (await _read())
        .where((item) => !deleted.contains(item.id))
        .toList();
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return local;
    try {
      final rows = await client
          .from('calendar_events')
          .select('id,title,starts_at,ends_at,note,updated_at')
          .eq('owner_id', user.id);
      final remoteVersions = <String, DateTime>{
        for (final row in rows)
          row['id'] as String:
              DateTime.tryParse(row['updated_at'] as String? ?? '') ??
              DateTime(0),
      };
      final foundConflicts = <String, CalendarEventConflict>{
        for (final item in await _readConflicts()) item.id: item,
      };
      final merged = <String, CalendarEvent>{
        for (final item in local) item.id: item,
      };
      for (final raw in rows) {
        final remote = CalendarEvent.fromJson(Map<String, Object?>.from(raw));
        if (deleted.contains(remote.id)) {
          try {
            await client
                .from('calendar_events')
                .delete()
                .eq('owner_id', user.id)
                .eq('id', remote.id);
          } catch (_) {}
          continue;
        }
        final old = merged[remote.id];
        if (old != null && _different(old, remote)) {
          foundConflicts[remote.id] = CalendarEventConflict(
            id: remote.id,
            localVersion: old,
            remoteVersion: remote,
          );
        }
        if (old == null ||
            (remote.updatedAt ?? DateTime(0)).isAfter(
              old.updatedAt ?? DateTime(0),
            )) {
          merged[remote.id] = remote;
        }
      }
      final result = merged.values.toList()
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      await _write(result);
      conflicts = foundConflicts.values.toList();
      await _writeConflicts(conflicts);
      for (final event in result) {
        final remoteUpdatedAt = remoteVersions[event.id];
        if (remoteUpdatedAt == null ||
            (event.updatedAt?.isAfter(remoteUpdatedAt) ?? false)) {
          await _upsert(event, user.id);
        }
      }
      return result;
    } catch (_) {
      conflicts = await _readConflicts();
      return local;
    }
  }

  bool _different(CalendarEvent a, CalendarEvent b) =>
      a.title != b.title ||
      a.note != b.note ||
      a.startsAt != b.startsAt ||
      a.endsAt != b.endsAt;

  Future<void> clearConflict(String id) async {
    conflicts.removeWhere((item) => item.id == id);
    await _writeConflicts(conflicts);
  }

  Future<void> save(List<CalendarEvent> events) async {
    final previous = await _read();
    final deleted = await _readDeleted();
    deleted.addAll(
      previous
          .map((item) => item.id)
          .where((id) => !events.any((item) => item.id == id)),
    );
    final now = DateTime.now().toUtc();
    final local = [
      for (final event in events)
        event.copyWithIdAndUpdated(
          id: event.id.isEmpty ? _uuid.v4() : event.id,
          updatedAt: now,
        ),
    ];
    await _write(local);
    await _writeDeleted(deleted);
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    try {
      for (final id in deleted) {
        await client
            .from('calendar_events')
            .delete()
            .eq('owner_id', user.id)
            .eq('id', id);
      }
      for (final event in local) {
        await _upsert(event, user.id);
      }
    } catch (_) {}
  }

  Future<void> migrateGuestDataToCurrentAccount() async {
    if (_client?.auth.currentUser == null) return;
    String? raw;
    try {
      raw =
          await _storage.read(key: 'smriti.calendar.v1.local') ??
          _fallback['smriti.calendar.v1.local'];
    } catch (_) {
      raw = _fallback['smriti.calendar.v1.local'];
    }
    if (raw == null || raw.isEmpty) return;
    try {
      final guest = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map(
            (item) => CalendarEvent.fromJson(Map<String, Object?>.from(item)),
          )
          .toList();
      final account = await load();
      final merged = <String, CalendarEvent>{
        for (final event in guest) event.id: event,
        for (final event in account) event.id: event,
      };
      await save(merged.values.toList());
    } catch (_) {
      // Guest data stays local if the account copy cannot be created.
    }
  }

  Future<Set<String>> _readDeleted() async {
    String? raw;
    try {
      raw = await _storage.read(key: _deletedKey) ?? _fallback[_deletedKey];
    } catch (_) {
      raw = _fallback[_deletedKey];
    }
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as List).whereType<String>().toSet();
    } catch (_) {
      return {};
    }
  }

  Future<List<CalendarEventConflict>> _readConflicts() async {
    String? raw;
    try {
      raw = await _storage.read(key: _conflictKey) ?? _fallback[_conflictKey];
    } catch (_) {
      raw = _fallback[_conflictKey];
    }
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map(
            (item) =>
                CalendarEventConflict.fromJson(Map<String, Object?>.from(item)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeConflicts(List<CalendarEventConflict> values) async {
    final raw = jsonEncode(values.map((item) => item.toJson()).toList());
    _fallback[_conflictKey] = raw;
    try {
      await _storage.write(key: _conflictKey, value: raw);
    } catch (_) {}
  }

  Future<void> _writeDeleted(Set<String> deleted) async {
    final raw = jsonEncode(deleted.toList());
    _fallback[_deletedKey] = raw;
    try {
      await _storage.write(key: _deletedKey, value: raw);
    } catch (_) {}
  }

  Future<void> _upsert(CalendarEvent event, String owner) async {
    await _client!.from('calendar_events').upsert({
      ...event.toJson(),
      'owner_id': owner,
      'starts_at': event.startsAt.toUtc().toIso8601String(),
      'ends_at': event.endsAt?.toUtc().toIso8601String(),
    });
  }

  Future<List<CalendarEvent>> _read() async {
    String? raw;
    try {
      raw = await _storage.read(key: _key) ?? _fallback[_key];
    } catch (_) {
      raw = _fallback[_key];
    }
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map(
            (item) => CalendarEvent.fromJson(Map<String, Object?>.from(item)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(List<CalendarEvent> events) async {
    final raw = jsonEncode(events.map((event) => event.toJson()).toList());
    _fallback[_key] = raw;
    try {
      await _storage.write(key: _key, value: raw);
    } catch (_) {}
  }
}

extension on CalendarEvent {
  CalendarEvent copyWithIdAndUpdated({
    required String id,
    required DateTime updatedAt,
  }) => CalendarEvent(
    id: id,
    title: title,
    startsAt: startsAt,
    endsAt: endsAt,
    note: note,
    updatedAt: updatedAt,
  );
}
