import '../models/everyday_records.dart';

class UpcomingReminderItem {
  const UpcomingReminderItem({
    required this.id,
    required this.title,
    required this.dueAt,
    required this.scheduledAt,
    required this.isMedication,
    this.isRefill = false,
    required this.done,
    this.description = '',
    this.kind = ReminderKind.task,
    this.category = ReminderCategory.other,
    this.location = '',
    this.peopleInvolved = const [],
    this.priority = false,
    this.dosage = '',
    this.instructions = '',
    this.medicationId,
    this.reminderId,
  });

  final String id;
  final String title;
  final DateTime dueAt;
  final DateTime scheduledAt;
  final bool isMedication;
  final bool isRefill;
  final bool done;
  final String description;
  final ReminderKind kind;
  final ReminderCategory category;
  final String location;
  final List<String> peopleInvolved;
  final bool priority;
  final String dosage;
  final String instructions;
  final String? medicationId;
  final String? reminderId;
}

class ReminderOccurrenceService {
  List<UpcomingReminderItem> upcoming({
    required List<ReminderRecord> reminders,
    required List<MedicationRecord> medications,
    DateTime? from,
    int days = 14,
  }) {
    final start = from ?? DateTime.now();
    final firstDay = DateTime(start.year, start.month, start.day);
    final result = <UpcomingReminderItem>[];

    for (final reminder in reminders.where((item) => item.active)) {
      final base = reminder.scheduledAt;
      if (base == null) continue;
      for (var offset = 0; offset < days; offset++) {
        final day = firstDay.add(Duration(days: offset));
        if (day.isBefore(_dateOnly(base)) || !_repeatsOn(reminder, day)) {
          continue;
        }
        if (reminder.isCompletedFor(day)) continue;
        var due = DateTime(
          day.year,
          day.month,
          day.day,
          base.hour,
          base.minute,
        );
        if (reminder.snoozedOccurrenceKey == _dateKey(day) &&
            reminder.snoozedUntil != null) {
          due = reminder.snoozedUntil!;
        }
        result.add(UpcomingReminderItem(
          id: 'reminder:${reminder.id}:${_dateKey(day)}',
          reminderId: reminder.id,
          title: reminder.text,
          description: reminder.description,
          kind: reminder.kind,
          dueAt: due,
          scheduledAt: DateTime(
            day.year,
            day.month,
            day.day,
            base.hour,
            base.minute,
          ),
          isMedication: false,
          done: reminder.isCompletedFor(day),
          category: reminder.category,
          location: reminder.location,
          peopleInvolved: reminder.peopleInvolved,
          priority: reminder.priority,
        ));
      }
    }

    for (final medication in medications) {
      final refillAt = medication.refillReminderDate;
      if (refillAt != null &&
          !refillAt.isBefore(_dateOnly(firstDay)) &&
          !refillAt.isAfter(firstDay.add(Duration(days: days - 1)))) {
        final at = DateTime(
          refillAt.year,
          refillAt.month,
          refillAt.day,
          9,
        );
        result.add(UpcomingReminderItem(
          id: 'refill:${medication.id}:${_dateKey(refillAt)}',
          medicationId: medication.id,
          title: 'Refill ${medication.name}',
          dueAt: at,
          scheduledAt: at,
          isMedication: false,
          isRefill: true,
          done: false,
          category: ReminderCategory.health,
        ));
      }
      for (var offset = 0; offset < days; offset++) {
        final day = firstDay.add(Duration(days: offset));
        if (medication.startDate != null &&
            day.isBefore(_dateOnly(medication.startDate!))) {
          continue;
        }
        if (medication.endDate != null &&
            day.isAfter(_dateOnly(medication.endDate!))) {
          continue;
        }
        if (!_medicationIsScheduledOn(medication, day)) continue;
        for (final minute in medication.scheduledTimes) {
          final scheduledAt = DateTime(
            day.year,
            day.month,
            day.day,
            minute ~/ 60,
            minute % 60,
          );
          final log = medication.logs
              .where((item) => _sameMinute(item.scheduledAt, scheduledAt))
              .fold<MedicationLog?>(null, (latest, item) {
            if (latest == null ||
                item.confirmedAt.isAfter(latest.confirmedAt)) {
              return item;
            }
            return latest;
          });
          if (log?.status == MedicationLogStatus.taken ||
              log?.status == MedicationLogStatus.skipped) {
            continue;
          }
          final due = log?.status == MedicationLogStatus.snoozed &&
                  log?.snoozedUntil != null
              ? log!.snoozedUntil!
              : scheduledAt;
          result.add(UpcomingReminderItem(
            id: 'medication:${medication.id}:${scheduledAt.toIso8601String()}',
            medicationId: medication.id,
            title: medication.name,
            description: medication.instructions,
            dueAt: due,
            scheduledAt: scheduledAt,
            isMedication: true,
            done: false,
            category: ReminderCategory.health,
            dosage: medication.dosage,
            instructions: medication.instructions,
          ));
        }
      }
    }

    result.sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return result;
  }

  bool _medicationIsScheduledOn(MedicationRecord medication, DateTime date) {
    final anchor = medication.startDate ?? DateTime.now();
    return switch (medication.frequency) {
      MedicationFrequency.daily => true,
      MedicationFrequency.weekdays => date.weekday <= DateTime.friday,
      MedicationFrequency.weekends => date.weekday >= DateTime.saturday,
      MedicationFrequency.weekly => date.weekday == anchor.weekday,
      MedicationFrequency.monthly => date.day ==
          (anchor.day <= DateTime(date.year, date.month + 1, 0).day
              ? anchor.day
              : DateTime(date.year, date.month + 1, 0).day),
    };
  }

  bool _repeatsOn(ReminderRecord reminder, DateTime date) {
    final base = reminder.scheduledAt!;
    return switch (reminder.recurrence) {
      ReminderRecurrence.none => _sameDay(base, date),
      ReminderRecurrence.daily => true,
      ReminderRecurrence.weekdays => date.weekday <= DateTime.friday,
      ReminderRecurrence.weekends => date.weekday >= DateTime.saturday,
      ReminderRecurrence.specificDays =>
        reminder.recurrenceDays.contains(date.weekday),
      ReminderRecurrence.weekly => date.weekday == base.weekday,
      ReminderRecurrence.monthly => date.day ==
          (base.day <= DateTime(date.year, date.month + 1, 0).day
              ? base.day
              : DateTime(date.year, date.month + 1, 0).day),
      ReminderRecurrence.annually => date.month == base.month &&
          date.day ==
              (base.day <= DateTime(date.year, base.month + 1, 0).day
                  ? base.day
                  : DateTime(date.year, base.month + 1, 0).day),
    };
  }

  bool _sameMinute(DateTime a, DateTime b) =>
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day &&
      a.hour == b.hour &&
      a.minute == b.minute;

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
