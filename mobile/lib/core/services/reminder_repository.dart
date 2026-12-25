import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/supabase_runtime.dart';
import '../models/everyday_records.dart';

class ReminderSnapshot {
  const ReminderSnapshot({required this.reminders, required this.medications});

  final List<ReminderRecord> reminders;
  final List<MedicationRecord> medications;
}

/// Local first storage for reminder and medication records. Secure local
/// storage remains the source of truth while offline; signed-in accounts are
/// merged by updatedAt and synchronized through owner-only Supabase tables.
class ReminderRepository {
  ReminderRepository({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = {};

  SupabaseClient? get _client => SupabaseRuntime.client;

  String get _accountKey => _client?.auth.currentUser?.id ?? 'local';

  String get _remindersKey => 'smriti.reminders.v2.$_accountKey';
  String get _medicationsKey => 'smriti.medications.v1.$_accountKey';

  Future<ReminderSnapshot> load() async {
    final local = ReminderSnapshot(
      reminders: await _readList(_remindersKey, ReminderRecord.fromJson),
      medications: await _readList(_medicationsKey, MedicationRecord.fromJson),
    );
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return local;

    try {
      final cloudReminders = await client
          .from('reminders')
          .select()
          .eq('owner_id', user.id);
      final cloudMedications = await client
          .from('medications')
          .select('*, medication_schedules(*), medication_logs(*)')
          .eq('owner_id', user.id);
      final merged = ReminderSnapshot(
        reminders: _mergeById(
          local.reminders,
          cloudReminders.map(
            (row) => ReminderRecord.fromJson(Map<String, Object?>.from(row)),
          ),
          (item) => item.id,
          (item) => item.updatedAt,
        ),
        medications: _mergeById(
          local.medications,
          cloudMedications.map(
            (row) => _medicationFromCloud(Map<String, Object?>.from(row)),
          ),
          (item) => item.id,
          (item) => item.updatedAt,
        ),
      );
      await save(merged.reminders, merged.medications);
      return merged;
    } catch (_) {
      // Keep secure local data available if the schema has not been applied,
      // credentials are unavailable, or the device is offline.
      return local;
    }
  }

  Future<void> migrateGuestDataToCurrentAccount() async {
    if (_client?.auth.currentUser == null) return;
    try {
      final reminders = await _readList(
        'smriti.reminders.v2.local',
        ReminderRecord.fromJson,
      );
      final medications = await _readList(
        'smriti.medications.v1.local',
        MedicationRecord.fromJson,
      );
      if (reminders.isEmpty && medications.isEmpty) return;
      final account = await load();
      await save(
        _mergeById(
          account.reminders,
          reminders,
          (item) => item.id,
          (item) => item.updatedAt,
        ),
        _mergeById(
          account.medications,
          medications,
          (item) => item.id,
          (item) => item.updatedAt,
        ),
      );
    } catch (_) {
      // Guest data remains in local storage if account migration is unavailable.
    }
  }

  Future<void> save(
    List<ReminderRecord> reminders,
    List<MedicationRecord> medications,
  ) async {
    final remindersJson = jsonEncode(
      reminders.map((item) => item.toJson()).toList(),
    );
    final medicationsJson = jsonEncode(
      medications.map((item) => item.toJson()).toList(),
    );
    try {
      await _storage.write(key: _remindersKey, value: remindersJson);
      await _storage.write(key: _medicationsKey, value: medicationsJson);
    } catch (_) {
      _memoryFallback[_remindersKey] = remindersJson;
      _memoryFallback[_medicationsKey] = medicationsJson;
    }
    await _syncToCloud(reminders, medications);
  }

  Future<List<T>> _readList<T>(
    String key,
    T Function(Map<String, Object?>) decode,
  ) async {
    String? raw;
    try {
      raw = await _storage.read(key: key);
    } catch (_) {
      raw = _memoryFallback[key];
    }
    raw ??= _memoryFallback[key];
    if (raw == null || raw.isEmpty) return <T>[];
    try {
      final value = jsonDecode(raw);
      if (value is! List) return <T>[];
      return value
          .whereType<Map>()
          .map((item) => decode(Map<String, Object?>.from(item)))
          .toList();
    } catch (_) {
      return <T>[];
    }
  }

  List<T> _mergeById<T>(
    List<T> local,
    Iterable<T> cloud,
    String Function(T) idOf,
    DateTime? Function(T) updatedAtOf,
  ) {
    final result = <String, T>{for (final item in local) idOf(item): item};
    for (final remote in cloud) {
      final id = idOf(remote);
      final current = result[id];
      if (current == null ||
          (updatedAtOf(remote)?.isAfter(
                updatedAtOf(current) ?? DateTime.fromMillisecondsSinceEpoch(0),
              ) ??
              false)) {
        result[id] = remote;
      }
    }
    return result.values.toList();
  }

  Future<void> _syncToCloud(
    List<ReminderRecord> reminders,
    List<MedicationRecord> medications,
  ) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    try {
      final existingReminders = await client
          .from('reminders')
          .select('id')
          .eq('owner_id', user.id);
      final reminderIds = reminders.map((item) => item.id).toSet();
      for (final row in existingReminders) {
        final id = row['id'] as String;
        if (!reminderIds.contains(id)) {
          await client
              .from('reminders')
              .delete()
              .eq('id', id)
              .eq('owner_id', user.id);
        }
      }
      if (reminders.isNotEmpty) {
        final now = DateTime.now().toIso8601String();
        await client.from('reminders').upsert([
          for (final reminder in reminders)
            {
              ...reminder.toJson(),
              'created_at': reminder.createdAt?.toIso8601String() ?? now,
              'updated_at': reminder.updatedAt?.toIso8601String() ?? now,
              'owner_id': user.id,
            },
        ]);
      }

      final existingMedications = await client
          .from('medications')
          .select('id')
          .eq('owner_id', user.id);
      final medicationIds = medications.map((item) => item.id).toSet();
      for (final row in existingMedications) {
        final id = row['id'] as String;
        if (!medicationIds.contains(id)) {
          await client
              .from('medications')
              .delete()
              .eq('id', id)
              .eq('owner_id', user.id);
        }
      }
      for (final medication in medications) {
        await client.from('medications').upsert({
          'id': medication.id,
          'owner_id': user.id,
          'name': medication.name,
          'dosage': medication.dosage,
          'instructions': medication.instructions,
          'start_date': medication.startDate?.toIso8601String(),
          'end_date': medication.endDate?.toIso8601String(),
          'prescribing_clinician': medication.prescribingClinician,
          'refill_reminder_date': medication.refillReminderDate
              ?.toIso8601String(),
          'notes': medication.notes,
          'updated_at':
              medication.updatedAt?.toIso8601String() ??
              DateTime.now().toIso8601String(),
        });
        await client
            .from('medication_schedules')
            .delete()
            .eq('medication_id', medication.id)
            .eq('owner_id', user.id);
        if (medication.scheduledTimes.isNotEmpty) {
          await client.from('medication_schedules').insert([
            for (final minute in medication.scheduledTimes)
              {
                'medication_id': medication.id,
                'owner_id': user.id,
                'scheduled_time': _sqlTime(minute),
                'recurrence_rule': medication.frequency.name,
              },
          ]);
        }
        final existingLogs = await client
            .from('medication_logs')
            .select('id')
            .eq('medication_id', medication.id)
            .eq('owner_id', user.id);
        final currentLogIds = medication.logs.map((item) => item.id).toSet();
        for (final row in existingLogs) {
          final id = row['id'] as String;
          if (!currentLogIds.contains(id)) {
            await client
                .from('medication_logs')
                .delete()
                .eq('id', id)
                .eq('owner_id', user.id);
          }
        }
        if (medication.logs.isNotEmpty) {
          await client.from('medication_logs').upsert([
            for (final log in medication.logs)
              {
                ...log.toJson(),
                'medication_id': medication.id,
                'owner_id': user.id,
              },
          ]);
        }
      }
    } catch (_) {
      // Data is already committed locally. The next load/save retries sync.
    }
  }

  MedicationRecord _medicationFromCloud(Map<String, Object?> row) {
    final schedules = row['medication_schedules'] as List? ?? const [];
    final logs = row['medication_logs'] as List? ?? const [];
    return MedicationRecord.fromJson({
      ...row,
      'scheduled_times': [
        for (final schedule in schedules.whereType<Map>())
          _minuteFromSql(schedule['scheduled_time'] as String? ?? '00:00'),
      ],
      'frequency': schedules.isEmpty
          ? MedicationFrequency.daily.name
          : schedules.first['recurrence_rule'] as String? ??
                MedicationFrequency.daily.name,
      'logs': logs,
    });
  }

  String _sqlTime(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}:00';

  int _minuteFromSql(String time) {
    final parts = time.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }
}
