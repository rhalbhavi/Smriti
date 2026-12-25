import 'package:flutter/foundation.dart';

@immutable
class ContactRecord {
  const ContactRecord({
    required this.name,
    this.id = '',
    this.relationship = '',
    this.relationshipConfirmed = false,
    this.phone = '',
    this.birthday,
    this.updatedAt,
    this.photoAssetId,
    this.photoSource,
    this.previousPhotoAssetId,
  });

  final String id;
  final String name;
  final String relationship;

  /// True only when the user has explicitly confirmed this relationship.
  /// Automatic relationship inference is a FUTURE FEATURE (see docs).
  final bool relationshipConfirmed;
  final String phone;
  final DateTime? birthday;
  final DateTime? updatedAt;
  final String? photoAssetId;
  final String? photoSource;
  final String? previousPhotoAssetId;

  ContactRecord copyWith({
    String? id,
    String? name,
    String? relationship,
    bool? relationshipConfirmed,
    String? phone,
    DateTime? birthday,
    DateTime? updatedAt,
    String? photoAssetId,
    String? photoSource,
    String? previousPhotoAssetId,
  }) => ContactRecord(
    id: id ?? this.id,
    name: name ?? this.name,
    relationship: relationship ?? this.relationship,
    relationshipConfirmed: relationshipConfirmed ?? this.relationshipConfirmed,
    phone: phone ?? this.phone,
    birthday: birthday ?? this.birthday,
    updatedAt: updatedAt ?? this.updatedAt,
    photoAssetId: photoAssetId ?? this.photoAssetId,
    photoSource: photoSource ?? this.photoSource,
    previousPhotoAssetId: previousPhotoAssetId ?? this.previousPhotoAssetId,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'relationship': relationship,
    'relationship_confirmed': relationshipConfirmed,
    'phone': phone,
    'birthday': birthday?.toIso8601String(),
    'updated_at': updatedAt?.toIso8601String(),
    'photo_asset_id': photoAssetId,
    'photo_source': photoSource,
    'previous_photo_asset_id': previousPhotoAssetId,
  };

  factory ContactRecord.fromJson(Map<String, Object?> json) => ContactRecord(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    relationship: json['relationship'] as String? ?? '',
    relationshipConfirmed: json['relationship_confirmed'] as bool? ?? false,
    phone: json['phone'] as String? ?? '',
    birthday: DateTime.tryParse(json['birthday'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
    photoAssetId: json['photo_asset_id'] as String?,
    photoSource: json['photo_source'] as String?,
    previousPhotoAssetId: json['previous_photo_asset_id'] as String?,
  );
}

enum ReminderCategory {
  personal,
  family,
  household,
  health,
  appointment,
  other,
}

enum ReminderKind { task, appointment, birthday }

enum ReminderRecurrence {
  none,
  daily,
  weekdays,
  weekends,
  specificDays,
  weekly,
  monthly,
  annually,
}

@immutable
class ReminderRecord {
  const ReminderRecord({
    required this.text,
    this.id = '',
    this.description = '',
    this.kind = ReminderKind.task,
    this.category = ReminderCategory.personal,
    this.scheduledAt,
    this.location = '',
    this.peopleInvolved = const [],
    this.advanceNotificationMinutes = const [],
    this.recurrence = ReminderRecurrence.none,
    this.recurrenceDays = const [],
    this.priority = false,
    this.done = false,
    this.active = true,
    this.notificationEnabled = true,
    this.snoozedUntil,
    this.snoozedOccurrenceKey,
    this.completedOccurrenceKeys = const {},
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String text;
  final String description;
  final ReminderKind kind;
  final ReminderCategory category;
  final DateTime? scheduledAt;
  final String location;
  final List<String> peopleInvolved;

  /// Extra notifications scheduled before this event, in minutes.
  final List<int> advanceNotificationMinutes;
  final ReminderRecurrence recurrence;

  /// ISO weekday numbers, Monday=1 through Sunday=7.
  final List<int> recurrenceDays;
  final bool priority;

  /// Completion state for one-time reminders only.
  final bool done;
  final bool active;
  final bool notificationEnabled;
  final DateTime? snoozedUntil;
  final String? snoozedOccurrenceKey;

  /// Local date keys in yyyy-MM-dd format for recurring occurrences.
  final Set<String> completedOccurrenceKeys;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get title => text;

  bool isCompletedFor(DateTime date) => recurrence == ReminderRecurrence.none
      ? done
      : completedOccurrenceKeys.contains(_dateKey(date));

  ReminderRecord copyWith({
    String? id,
    String? text,
    String? description,
    ReminderKind? kind,
    ReminderCategory? category,
    DateTime? scheduledAt,
    String? location,
    List<String>? peopleInvolved,
    List<int>? advanceNotificationMinutes,
    ReminderRecurrence? recurrence,
    List<int>? recurrenceDays,
    bool? priority,
    bool? done,
    bool? active,
    bool? notificationEnabled,
    DateTime? snoozedUntil,
    String? snoozedOccurrenceKey,
    Set<String>? completedOccurrenceKeys,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => ReminderRecord(
    id: id ?? this.id,
    text: text ?? this.text,
    description: description ?? this.description,
    kind: kind ?? this.kind,
    category: category ?? this.category,
    scheduledAt: scheduledAt ?? this.scheduledAt,
    location: location ?? this.location,
    peopleInvolved: peopleInvolved ?? this.peopleInvolved,
    advanceNotificationMinutes:
        advanceNotificationMinutes ?? this.advanceNotificationMinutes,
    recurrence: recurrence ?? this.recurrence,
    recurrenceDays: recurrenceDays ?? this.recurrenceDays,
    priority: priority ?? this.priority,
    done: done ?? this.done,
    active: active ?? this.active,
    notificationEnabled: notificationEnabled ?? this.notificationEnabled,
    snoozedUntil: snoozedUntil ?? this.snoozedUntil,
    snoozedOccurrenceKey: snoozedOccurrenceKey ?? this.snoozedOccurrenceKey,
    completedOccurrenceKeys:
        completedOccurrenceKeys ?? this.completedOccurrenceKeys,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': text,
    'description': description,
    'event_type': kind.name,
    'category': category.name,
    'scheduled_at': scheduledAt?.toIso8601String(),
    'location': location,
    'people_involved': peopleInvolved,
    'advance_notification_minutes': advanceNotificationMinutes,
    'recurrence_rule': recurrence.name,
    'recurrence_days': recurrenceDays,
    'priority': priority,
    'is_completed': done,
    'completed_occurrences': completedOccurrenceKeys.toList(),
    'is_active': active,
    'notification_enabled': notificationEnabled,
    'snoozed_until': snoozedUntil?.toIso8601String(),
    'snoozed_occurrence_key': snoozedOccurrenceKey,
    'created_at': createdAt?.toIso8601String(),
    'updated_at': updatedAt?.toIso8601String(),
  };

  factory ReminderRecord.fromJson(Map<String, Object?> json) => ReminderRecord(
    id: json['id'] as String? ?? '',
    text: json['title'] as String? ?? json['text'] as String? ?? '',
    description: json['description'] as String? ?? '',
    kind: ReminderKind.values.firstWhere(
      (item) => item.name == json['event_type'],
      orElse: () => ReminderKind.task,
    ),
    category: ReminderCategory.values.firstWhere(
      (item) => item.name == json['category'],
      orElse: () => ReminderCategory.personal,
    ),
    scheduledAt: DateTime.tryParse(
      (json['scheduled_at'] ?? json['due_at']) as String? ?? '',
    ),
    location: json['location'] as String? ?? '',
    peopleInvolved: (json['people_involved'] as List? ?? const [])
        .whereType<String>()
        .toList(),
    advanceNotificationMinutes:
        (json['advance_notification_minutes'] as List? ?? const [])
            .whereType<num>()
            .map((item) => item.toInt())
            .toList(),
    recurrence: ReminderRecurrence.values.firstWhere(
      (item) => item.name == json['recurrence_rule'],
      orElse: () => ReminderRecurrence.none,
    ),
    recurrenceDays: (json['recurrence_days'] as List? ?? const [])
        .whereType<num>()
        .map((item) => item.toInt())
        .toList(),
    priority: json['priority'] as bool? ?? false,
    done: json['is_completed'] as bool? ?? json['done'] as bool? ?? false,
    active: json['is_active'] as bool? ?? true,
    notificationEnabled: json['notification_enabled'] as bool? ?? true,
    snoozedUntil: DateTime.tryParse(json['snoozed_until'] as String? ?? ''),
    snoozedOccurrenceKey: json['snoozed_occurrence_key'] as String?,
    completedOccurrenceKeys:
        (json['completed_occurrences'] as List? ?? const [])
            .whereType<String>()
            .toSet(),
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
  );

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

enum MedicationLogStatus { taken, skipped, snoozed }

enum MedicationFrequency { daily, weekdays, weekends, weekly, monthly }

@immutable
class MedicationRecord {
  const MedicationRecord({
    required this.id,
    required this.name,
    this.dosage = '',
    this.instructions = '',
    this.frequency = MedicationFrequency.daily,
    this.scheduledTimes = const [],
    this.startDate,
    this.endDate,
    this.prescribingClinician = '',
    this.refillReminderDate,
    this.notes = '',
    this.logs = const [],
    this.updatedAt,
  });

  final String id;
  final String name;
  final String dosage;
  final String instructions;
  final MedicationFrequency frequency;

  /// Minutes after midnight for each user-entered schedule.
  final List<int> scheduledTimes;
  final DateTime? startDate;
  final DateTime? endDate;
  final String prescribingClinician;
  final DateTime? refillReminderDate;
  final String notes;
  final List<MedicationLog> logs;
  final DateTime? updatedAt;

  MedicationRecord copyWith({
    String? name,
    String? dosage,
    String? instructions,
    MedicationFrequency? frequency,
    List<int>? scheduledTimes,
    DateTime? startDate,
    DateTime? endDate,
    String? prescribingClinician,
    DateTime? refillReminderDate,
    String? notes,
    List<MedicationLog>? logs,
    DateTime? updatedAt,
  }) => MedicationRecord(
    id: id,
    name: name ?? this.name,
    dosage: dosage ?? this.dosage,
    instructions: instructions ?? this.instructions,
    frequency: frequency ?? this.frequency,
    scheduledTimes: scheduledTimes ?? this.scheduledTimes,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    prescribingClinician: prescribingClinician ?? this.prescribingClinician,
    refillReminderDate: refillReminderDate ?? this.refillReminderDate,
    notes: notes ?? this.notes,
    logs: logs ?? this.logs,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'dosage': dosage,
    'instructions': instructions,
    'frequency': frequency.name,
    'scheduled_times': scheduledTimes,
    'start_date': startDate?.toIso8601String(),
    'end_date': endDate?.toIso8601String(),
    'prescribing_clinician': prescribingClinician,
    'refill_reminder_date': refillReminderDate?.toIso8601String(),
    'notes': notes,
    'logs': logs.map((item) => item.toJson()).toList(),
    'updated_at': updatedAt?.toIso8601String(),
  };

  factory MedicationRecord.fromJson(Map<String, Object?> json) =>
      MedicationRecord(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        dosage: json['dosage'] as String? ?? '',
        instructions: json['instructions'] as String? ?? '',
        frequency: MedicationFrequency.values.firstWhere(
          (item) => item.name == json['frequency'],
          orElse: () => MedicationFrequency.daily,
        ),
        scheduledTimes: (json['scheduled_times'] as List? ?? const [])
            .whereType<num>()
            .map((item) => item.toInt())
            .toList(),
        startDate: DateTime.tryParse(json['start_date'] as String? ?? ''),
        endDate: DateTime.tryParse(json['end_date'] as String? ?? ''),
        prescribingClinician: json['prescribing_clinician'] as String? ?? '',
        refillReminderDate: DateTime.tryParse(
          json['refill_reminder_date'] as String? ?? '',
        ),
        notes: json['notes'] as String? ?? '',
        logs: (json['logs'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) => MedicationLog.fromJson(Map<String, Object?>.from(item)),
            )
            .toList(),
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
      );
}

@immutable
class MedicationLog {
  const MedicationLog({
    required this.id,
    required this.scheduledAt,
    required this.status,
    required this.confirmedAt,
    this.notes = '',
    this.snoozedUntil,
  });

  final String id;
  final DateTime scheduledAt;
  final MedicationLogStatus status;
  final DateTime confirmedAt;
  final String notes;
  final DateTime? snoozedUntil;

  Map<String, Object?> toJson() => {
    'id': id,
    'scheduled_at': scheduledAt.toIso8601String(),
    'status': status.name,
    'confirmed_at': confirmedAt.toIso8601String(),
    'notes': notes,
    'snoozed_until': snoozedUntil?.toIso8601String(),
  };

  factory MedicationLog.fromJson(Map<String, Object?> json) => MedicationLog(
    id: json['id'] as String? ?? '',
    scheduledAt:
        DateTime.tryParse(json['scheduled_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    status: MedicationLogStatus.values.firstWhere(
      (item) => item.name == json['status'],
      orElse: () => MedicationLogStatus.skipped,
    ),
    confirmedAt:
        DateTime.tryParse(json['confirmed_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    notes: json['notes'] as String? ?? '',
    snoozedUntil: DateTime.tryParse(json['snoozed_until'] as String? ?? ''),
  );
}

@immutable
class MusicTrackRecord {
  const MusicTrackRecord({
    required this.title,
    required this.artist,
    this.playlistName,
    this.artworkUrl,
  });

  final String title;
  final String artist;
  final String? playlistName;
  final String? artworkUrl;
}

@immutable
class MissedCallRecord {
  const MissedCallRecord({
    required this.callerName,
    this.phone = '',
    this.timestamp,
    this.confirmedRelationship,
  });

  final String callerName;
  final String phone;
  final DateTime? timestamp;

  /// Must come ONLY from an explicitly confirmed relationship field on a
  /// matching contact/profile record—never inferred automatically.
  final String? confirmedRelationship;

  /// Formats caller display as `Name (Relationship)` when [confirmedRelationship]
  /// is explicitly present, or just `Name` otherwise.
  String get formattedCaller {
    final rel = confirmedRelationship?.trim() ?? '';
    return rel.isEmpty ? callerName : '$callerName ($rel)';
  }
}

/// Looks up an explicitly confirmed relationship for a caller from [contacts].
///
/// TODO(future-relationship-id): Automatic relationship identification from
/// user-approved signals is a FUTURE FEATURE and must NOT be implemented here.
/// Currently this only returns a relationship when `relationshipConfirmed` is
/// explicitly true on a matching [ContactRecord].
String? findConfirmedRelationship({
  required List<ContactRecord> contacts,
  String? phone,
  String? callerName,
}) {
  final normalizedPhone = (phone ?? '').replaceAll(RegExp(r'\s+'), '');
  final normalizedName = (callerName ?? '').trim().toLowerCase();

  for (final contact in contacts) {
    if (!contact.relationshipConfirmed) continue;
    final rel = contact.relationship.trim();
    if (rel.isEmpty) continue;

    final contactPhone = contact.phone.replaceAll(RegExp(r'\s+'), '');
    final phoneMatches =
        normalizedPhone.isNotEmpty && contactPhone == normalizedPhone;
    final nameMatches =
        normalizedName.isNotEmpty &&
        contact.name.trim().toLowerCase() == normalizedName;
    if (phoneMatches || nameMatches) {
      return rel;
    }
  }
  return null;
}
