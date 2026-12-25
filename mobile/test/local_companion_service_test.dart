import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/everyday_records.dart';
import 'package:smriti/core/models/gentle_recall.dart';
import 'package:smriti/core/services/local_companion_service.dart';

void main() {
  const service = LocalCompanionService();

  test('answers today questions from real saved reminders', () {
    final now = DateTime(2026, 12, 23, 9);
    final result = service.answer(
      query: 'What am I doing today?',
      reminders: [
        ReminderRecord(
          id: 'r1',
          text: 'Call Riya',
          scheduledAt: DateTime(2026, 12, 23, 10),
        ),
      ],
      medications: const [],
      contacts: const [],
      stories: const [],
      now: now,
    );
    expect(result, contains('10:00 AM'));
    expect(result, contains('Call Riya'));
  });

  test('answers tomorrow and medication questions from stored schedules', () {
    final answer = service.answer(
      query: 'What medications do I need to take tomorrow?',
      reminders: const [],
      medications: [
        const MedicationRecord(
          id: 'med-1',
          name: 'Vitamin D',
          dosage: '1 tablet',
          frequency: MedicationFrequency.daily,
          scheduledTimes: [8 * 60],
        ),
      ],
      contacts: const [],
      stories: const [],
      now: DateTime(2026, 12, 23, 10),
    );

    expect(answer, contains('tomorrow'));
    expect(answer, contains('Vitamin D'));
    expect(answer, contains('1 tablet'));
  });

  test('answers birthday questions only from a saved contact date', () {
    final result = service.answer(
      query: 'When is Riya birthday?',
      reminders: const [],
      medications: const [],
      contacts: [ContactRecord(name: 'Riya', birthday: DateTime(1994, 7, 8))],
      stories: const [],
    );
    expect(result, contains('July 8'));
  });

  test('does not invent answers for unsupported questions', () {
    expect(
      service.answer(
        query: 'Tell me about quantum mechanics',
        reminders: const [],
        medications: const [],
        contacts: const [],
        stories: const [],
      ),
      isNull,
    );
  });

  test('labels family contributions and AI summaries accurately', () {
    final result = service.answer(
      query: 'What story did I tell you about the garden?',
      reminders: const [],
      medications: const [],
      contacts: const [],
      stories: [
        RecallStory(
          id: 's1',
          title: 'Garden',
          text: 'We planted roses.',
          contextType: RecallContextType.story,
          source: RecallStorySource.aiSummary,
          createdAt: DateTime(2026, 12, 1),
        ),
      ],
    );
    expect(result, startsWith('A saved AI summary says'));
    expect(result, contains('We planted roses.'));
  });

  test('does not mistake weather today for reminders', () {
    final result = service.answer(
      query: 'whats the weather today',
      reminders: const [],
      medications: const [],
      contacts: const [],
      stories: const [],
    );
    expect(result, isNotNull);
    expect(result!.toLowerCase(), isNot(contains('reminder')));
    expect(result.toLowerCase(), isNot(contains('medication')));
    expect(result.toLowerCase(), contains("don't have access"));
  });

  test('gives simple natural answer when asked where someone is', () {
    final result = service.answer(
      query: 'where is my son',
      reminders: const [],
      medications: const [],
      contacts: const [],
      stories: const [],
    );
    expect(result, contains("don't know where your son is"));
    expect(result!.toLowerCase(), isNot(contains('chat platform')));
    expect(result.toLowerCase(), isNot(contains('parent')));
  });

  test('responds warmly to feelings like sadness', () {
    final result = service.answer(
      query: 'im feeling sad',
      reminders: const [],
      medications: const [],
      contacts: const [],
      stories: const [],
    );
    expect(result, isNotNull);
    expect(result!.toLowerCase(), isNot(contains('capability')));
    expect(result.toLowerCase(), contains('sorry'));
  });
}
