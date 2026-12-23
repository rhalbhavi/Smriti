import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/gentle_recall.dart';
import 'package:smriti/core/services/gentle_recall_service.dart';

void main() {
  group('GentleRecallService', () {
    test('offers context-specific prompt styles and avoids repeating styles',
        () {
      final service = GentleRecallService();
      const context = GentleRecallContext(
        type: RecallContextType.photo,
        subject: 'garden photo',
      );

      final prompt = service.promptFor(context);
      final nextStyles = service.availableStylesFor(context, prompt.style);

      expect(prompt.contextType, RecallContextType.photo);
      expect(prompt.prompt, contains('photograph'));
      expect(nextStyles, hasLength(2));
      expect(nextStyles, isNot(contains(prompt.style)));
    });

    test('only exposes hints from confirmed details or saved stories', () {
      final service = GentleRecallService();
      const context = GentleRecallContext(
        type: RecallContextType.photo,
        subject: 'garden photo',
        confirmedDetails: {'place': 'our old garden'},
      );

      final prompt = service.promptFor(context);
      final untrusted = service.validateResponse({
        'context_type': 'photo',
        'prompt_type': 'openRecall',
        'prompt': 'Would you like to look at this together?',
        'actions': ['giveHint', 'skip'],
        'hint': 'This was taken at your wedding.',
      }, context);

      expect(prompt.hint, 'I have this saved: place: our old garden.');
      expect(untrusted?.hint, prompt.hint);
      expect(untrusted?.hint, isNot(contains('wedding')));
    });

    test('rejects mismatched and discouraging generated prompts', () {
      final service = GentleRecallService();
      const context = GentleRecallContext(
        type: RecallContextType.music,
        subject: 'a song',
      );

      expect(
        service.validateResponse({
          'context_type': 'photo',
          'prompt_type': 'openRecall',
          'prompt': 'Would you like to listen?',
        }, context),
        isNull,
      );
      expect(
        service.validateResponse({
          'context_type': 'music',
          'prompt_type': 'openRecall',
          'prompt': 'You forgot this song. Try harder.',
        }, context),
        isNull,
      );
    });

    test('always preserves a skip action from generated actions', () {
      final service = GentleRecallService();
      const context = GentleRecallContext(
        type: RecallContextType.contact,
        subject: 'Mina',
      );

      final prompt = service.validateResponse({
        'context_type': 'contact',
        'prompt_type': 'recognition',
        'prompt': 'Would you like to look through a saved moment?',
        'actions': ['giveHint', 'notARealAction'],
      }, context);

      expect(prompt?.actions, contains(RecallAction.skip));
      expect(prompt?.actions, contains(RecallAction.giveHint));
      expect(prompt?.actions, hasLength(2));
    });

    test('answers recall questions only with matching saved story text', () {
      final service = GentleRecallService();
      final story = RecallStory(
        id: '1',
        title: 'Sunday garden',
        text: 'We planted marigolds together.',
        contextType: RecallContextType.story,
        createdAt: DateTime(2024),
      );

      expect(
        service.replyAboutSavedStories(
            'What do I remember about Sunday garden?', [story]),
        contains('We planted marigolds together.'),
      );
      expect(
        service
            .replyAboutSavedStories('Tell me a story about the beach', [story]),
        contains("I don't have a saved story"),
      );
      expect(service.replyAboutSavedStories('Hello there', [story]), isNull);
    });

    test('context detail replies quote only provided facts', () {
      final service = GentleRecallService();
      const context = GentleRecallContext(
        type: RecallContextType.contact,
        subject: 'Mina',
        confirmedDetails: {'favorite song': 'Here Comes the Sun'},
      );

      final reply = service.replyAboutContextDetails(
        'What was Mina’s favorite song?',
        context,
      );

      expect(reply, contains('favorite song: Here Comes the Sun'));
      expect(reply, isNot(contains('relationship')));
    });
  });
}
