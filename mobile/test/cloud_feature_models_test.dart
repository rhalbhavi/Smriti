import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/calendar_event.dart';
import 'package:smriti/core/services/photo_library_repository.dart';

void main() {
  test('calendar event preserves timestamps and optional fields', () {
    final event = CalendarEvent(
      id: 'event-1',
      title: 'Family lunch',
      startsAt: DateTime.utc(2026, 12, 23, 12),
      endsAt: DateTime.utc(2026, 12, 23, 14),
      note: 'Bring dessert',
      updatedAt: DateTime.utc(2026, 12, 20),
    );

    final restored = CalendarEvent.fromJson(event.toJson());
    expect(restored.id, event.id);
    expect(restored.title, event.title);
    expect(restored.startsAt, event.startsAt);
    expect(restored.endsAt, event.endsAt);
    expect(restored.note, event.note);
  });

  test('photo metadata round trips only confirmed person tags', () {
    final photo = PhotoAsset(
      id: 'photo-1',
      name: 'Birthday.jpg',
      addedAt: DateTime.utc(2026, 12, 23),
      localPath: '/private/photo.jpg',
      storagePath: 'user-1/photo-1.jpg',
      albumId: 'album-1',
      people: const ['Asha'],
    );

    final restored = PhotoAsset.fromJson(photo.toJson());
    expect(restored.id, photo.id);
    expect(restored.storagePath, photo.storagePath);
    expect(restored.albumId, photo.albumId);
    expect(restored.people, ['Asha']);
  });

  test('calendar conflict preserves both device versions', () {
    final conflict = CalendarEventConflict(
      id: 'event-1',
      localVersion: CalendarEvent(
          id: 'event-1', title: 'Lunch', startsAt: DateTime.utc(2026, 12, 24)),
      remoteVersion: CalendarEvent(
          id: 'event-1',
          title: 'Lunch with Asha',
          startsAt: DateTime.utc(2026, 12, 24)),
    );
    final restored = CalendarEventConflict.fromJson(conflict.toJson());
    expect(restored.localVersion.title, 'Lunch');
    expect(restored.remoteVersion.title, 'Lunch with Asha');
  });

  test('photo conflict preserves local and remote metadata', () {
    final conflict = PhotoAssetConflict(
      id: 'photo-1',
      local: PhotoAsset(
          id: 'photo-1',
          name: 'Local name',
          addedAt: DateTime.utc(2026, 12, 23)),
      remote: PhotoAsset(
          id: 'photo-1',
          name: 'Tablet name',
          addedAt: DateTime.utc(2026, 12, 23)),
    );
    final restored = PhotoAssetConflict.fromJson(conflict.toJson());
    expect(restored.local.name, 'Local name');
    expect(restored.remote.name, 'Tablet name');
  });
}
