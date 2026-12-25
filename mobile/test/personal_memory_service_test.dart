import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/personal_memory.dart';
import 'package:smriti/core/services/personal_memory_service.dart';

void main() {
  const service = PersonalMemoryService();

  test('only explicit memory and preference requests create candidates', () {
    final explicit = service.parse('Remember that I enjoy gardening.');
    final preference = service.parse('I do not like classical music anymore.');
    final hypothetical = service.parse('What if I enjoyed gardening?');
    final ordinary = service.parse('I watered my garden this morning.');

    expect(explicit.kind, PersonalMemoryIntentKind.remember);
    expect(explicit.content, 'I enjoy gardening');
    expect(preference.kind, PersonalMemoryIntentKind.remember);
    expect(hypothetical.kind, PersonalMemoryIntentKind.none);
    expect(ordinary.kind, PersonalMemoryIntentKind.none);
  });

  test('parses review, delete, opt-out and refusal intents', () {
    expect(
      service.parse('What do you remember about me?').kind,
      PersonalMemoryIntentKind.review,
    );
    expect(
      service.parse('Forget what I told you about gardening').content,
      'gardening',
    );
    expect(
      service.parse("Don't remember anything about me").kind,
      PersonalMemoryIntentKind.disable,
    );
    expect(
      service.parse("Don't remember that").kind,
      PersonalMemoryIntentKind.decline,
    );
  });

  test('retrieves relevant saved memories and finds preference updates', () {
    final gardening = PersonalMemory(
      topic: 'preference',
      content: 'I enjoy gardening and growing herbs',
    );
    final music = PersonalMemory(
      topic: 'preference',
      content: 'I like classical music',
    );
    final memories = [gardening, music];

    expect(service.retrieve('Tell me about the herbs I grow', memories), [
      gardening,
    ]);
    final update = PersonalMemory(
      topic: 'preference',
      content: "I don't like classical music anymore",
    );
    expect(service.duplicateOrContradiction(update, memories), music);
  });

  test('recognises a relationship correction as an update candidate', () {
    final correction = service.parse("That's my nephew, not my grandson.");
    final previous = PersonalMemory(
      topic: 'relationship',
      content: 'Riya is my grandson',
    );

    expect(correction.kind, PersonalMemoryIntentKind.remember);
    final savedCandidate = PersonalMemory(
      topic: correction.topic,
      content: correction.content,
    );
    expect(
      service.duplicateOrContradiction(savedCandidate, [previous]),
      previous,
    );
    expect(
      service.contentAfterCorrection(savedCandidate, previous),
      'Riya is my nephew',
    );
  });
}
