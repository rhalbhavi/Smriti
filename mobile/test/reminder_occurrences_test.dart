import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/everyday_records.dart';
import 'package:smriti/core/services/reminder_occurrences.dart';

void main() {
  test('daily recurrence generates independent upcoming occurrences', () {
    final start = DateTime(2026, 12, 22, 8);
    final reminder = ReminderRecord(
      id: 'daily',
      text: 'Water the plants',
      recurrence: ReminderRecurrence.daily,
      scheduledAt: DateTime(2026, 12, 22, 8),
    );

    final items = ReminderOccurrenceService().upcoming(
      reminders: [reminder],
      medications: const [],
      from: start,
      days: 3,
    );

    expect(items.map((item) => item.dueAt.day), [22, 23, 24]);
  });

  test('annual birthday recurrence repeats on the month and day', () {
    final items = ReminderOccurrenceService().upcoming(
      reminders: [
        ReminderRecord(
          id: 'birthday',
          text: 'Mum birthday',
          kind: ReminderKind.birthday,
          recurrence: ReminderRecurrence.annually,
          scheduledAt: DateTime(1990, 12, 25, 10),
        ),
      ],
      medications: const [],
      from: DateTime(2026, 12, 22),
      days: 7,
    );

    expect(items, hasLength(1));
    expect(items.single.dueAt, DateTime(2026, 12, 25, 10));
  });

  test('Upcoming merges medication and task entries chronologically', () {
    final start = DateTime(2026, 12, 22);
    final items = ReminderOccurrenceService().upcoming(
      reminders: [
        ReminderRecord(
          id: 'task',
          text: 'Call family',
          scheduledAt: DateTime(2026, 12, 22, 12),
        ),
      ],
      medications: const [
        MedicationRecord(
          id: 'med',
          name: 'Medication',
          dosage: 'As prescribed',
          scheduledTimes: [8 * 60],
        ),
      ],
      from: start,
      days: 1,
    );

    expect(items.map((item) => item.title), ['Medication', 'Call family']);
    expect(items.first.isMedication, isTrue);
  });

  test('taken confirmation hides that medication occurrence only', () {
    final start = DateTime(2026, 12, 22);
    final medication = MedicationRecord(
      id: 'med',
      name: 'Medication',
      scheduledTimes: const [8 * 60],
      logs: [
        MedicationLog(
          id: 'taken',
          scheduledAt: DateTime(2026, 12, 22, 8),
          status: MedicationLogStatus.taken,
          confirmedAt: DateTime(2026, 12, 22, 8, 2),
        ),
      ],
    );

    final items = ReminderOccurrenceService().upcoming(
      reminders: const [],
      medications: [medication],
      from: start,
      days: 2,
    );

    expect(items, hasLength(1));
    expect(items.single.dueAt.day, 23);
  });
}
