import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/chat_thread.dart';
import 'package:smriti/core/models/everyday_records.dart';
import 'package:smriti/core/models/gentle_recall.dart';
import 'package:smriti/core/models/personal_memory.dart';
import 'package:smriti/core/services/account_data_repository.dart';

void main() {
  test(
    'account snapshot round trips contacts, stories, chats and tombstones',
    () {
      final snapshot = AccountDataSnapshot(
        contacts: [
          ContactRecord(
            id: 'person-1',
            name: 'Riya',
            relationship: 'Grand-Niece',
            relationshipConfirmed: true,
            phone: '+919876543210',
            updatedAt: DateTime.utc(2026, 12, 22),
          ),
        ],
        stories: [
          RecallStory(
            id: 'story-1',
            title: 'Garden',
            text: 'We planted jasmine together.',
            contextType: RecallContextType.story,
            createdAt: DateTime.utc(2026, 12, 20),
          ),
        ],
        threads: [
          ChatThread(
            id: 7,
            syncId: 'thread-1',
            title: 'A family song',
            messages: const [ChatMessage(isUser: true, text: 'Play this song')],
          ),
        ],
        memories: [
          PersonalMemory(
            id: 'memory-1',
            topic: 'interest',
            content: 'I enjoy gardening.',
            createdAt: DateTime.utc(2026, 12, 21),
            updatedAt: DateTime.utc(2026, 12, 22),
          ),
        ],
        storyConflicts: [
          RecallStoryConflict(
            storyId: 'story-1',
            localVersion: RecallStory(
              id: 'story-1',
              title: 'Garden',
              text: 'We planted jasmine together.',
              contextType: RecallContextType.story,
              createdAt: DateTime.utc(2026, 12, 20),
            ),
            remoteVersion: RecallStory(
              id: 'story-1',
              title: 'Garden',
              text: 'We planted roses together.',
              contextType: RecallContextType.story,
              createdAt: DateTime.utc(2026, 12, 20),
            ),
          ),
        ],
        deletedContactIds: const {'person-deleted'},
        deletedMemoryIds: const {'memory-deleted'},
        personalMemoryEnabled: false,
        speechRate: 0.42,
      );

      final restored = AccountDataSnapshot.fromJson(snapshot.toJson());
      expect(restored.contacts.single.relationshipConfirmed, isTrue);
      expect(restored.contacts.single.phone, '+919876543210');
      expect(restored.stories.single.text, 'We planted jasmine together.');
      expect(restored.threads.single.syncId, 'thread-1');
      expect(restored.deletedContactIds, contains('person-deleted'));
      expect(restored.memories.single.content, 'I enjoy gardening.');
      expect(restored.deletedMemoryIds, contains('memory-deleted'));
      expect(restored.personalMemoryEnabled, isFalse);
      expect(restored.speechRate, 0.42);
      expect(
        restored.storyConflicts.single.localVersion.text,
        'We planted jasmine together.',
      );
      expect(
        restored.storyConflicts.single.remoteVersion.text,
        'We planted roses together.',
      );
    },
  );
}
