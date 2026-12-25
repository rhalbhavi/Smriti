import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/services/active_recall_prompt_manager.dart';

void main() {
  group('ActiveRecallPromptManager', () {
    test('coordinates an open modal and global spontaneous cooldown', () {
      var now = DateTime(2026, 1, 1);
      final manager = ActiveRecallPromptManager(clock: () => now);

      expect(manager.begin('photo:one'), isTrue);
      expect(manager.begin('photo:two'), isFalse);
      manager.finish('photo:one', RecallPromptOutcome.deferred);
      expect(manager.begin('photo:two'), isFalse);

      now = now.add(const Duration(hours: 7));
      expect(manager.begin('photo:two'), isTrue);
    });

    test(
      'user initiated prompts respect modal gate and content exclusions',
      () {
        final manager = ActiveRecallPromptManager();
        manager.exclude('photo:private');
        expect(manager.begin('photo:private', userInitiated: true), isFalse);
        expect(manager.begin('photo:open', userInitiated: true), isTrue);
        expect(manager.begin('photo:other', userInitiated: true), isFalse);
      },
    );

    test(
      'spontaneous prompts can be disabled without blocking user requests',
      () {
        final manager = ActiveRecallPromptManager()..spontaneousEnabled = false;
        expect(manager.begin('photo:one'), isFalse);
        expect(manager.begin('photo:one', userInitiated: true), isTrue);
      },
    );
  });
}
