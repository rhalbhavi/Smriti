import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/everyday_records.dart';
import 'package:smriti/core/services/reminder_intent_parser.dart';

void main() {
  const parser = ReminderIntentParser();
  final now = DateTime(2026, 12, 23, 10);

  test('extracts a reminder title, relative date and explicit time', () {
    final result = parser.parse(
      'Remind me to call Riya tomorrow at 8 AM',
      now: now,
    );

    expect(result.reminder, isNotNull);
    expect(result.reminder!.text, 'call Riya');
    expect(result.reminder!.scheduledAt, DateTime(2026, 12, 24, 8));
    expect(result.reminder!.category, ReminderCategory.family);
  });

  test('requires a time instead of silently selecting one', () {
    final result = parser.parse(
      'Remind me to take my medicine tomorrow',
      now: now,
    );

    expect(result.reminder, isNull);
    expect(result.draftTitle, 'take my medicine');
    expect(result.clarification, contains('What time'));
    expect(result.category, ReminderCategory.health);
  });

  test('extracts recurring morning reminders with time', () {
    final result = parser.parse(
      'Remind me every morning to water plants at 7 AM',
      now: now,
    );

    expect(result.reminder, isNotNull);
    expect(result.reminder!.text, 'water plants');
    expect(result.reminder!.recurrence, ReminderRecurrence.daily);
    expect(result.reminder!.scheduledAt, DateTime(2026, 12, 23, 7));
  });

  test('does not treat ordinary chat as a reminder command', () {
    expect(
      parser.parse('What reminders do I have today?', now: now).isReminder,
      isFalse,
    );
  });
}
