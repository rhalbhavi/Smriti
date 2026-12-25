import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/services/account_data_repository.dart';
import 'package:smriti/core/services/calendar_repository.dart';
import 'package:smriti/core/services/guest_data_migration_service.dart';
import 'package:smriti/core/services/music_repository.dart';
import 'package:smriti/core/services/photo_library_repository.dart';
import 'package:smriti/core/services/reminder_repository.dart';

class _Reminders extends ReminderRepository {
  bool called = false;
  @override
  Future<void> migrateGuestDataToCurrentAccount() async {
    called = true;
  }
}

class _Music extends MusicRepository {
  bool called = false;
  @override
  Future<void> migrateGuestDataToCurrentAccount() async {
    called = true;
  }
}

class _AppData extends AccountDataRepository {
  bool called = false;
  @override
  Future<void> migrateGuestDataToCurrentAccount() async {
    called = true;
  }
}

class _Calendar extends CalendarRepository {
  bool called = false;
  @override
  Future<void> migrateGuestDataToCurrentAccount() async {
    called = true;
  }
}

class _Photos extends PhotoLibraryRepository {
  bool called = false;
  @override
  Future<void> migrateGuestDataToCurrentAccount() async {
    called = true;
  }
}

void main() {
  test('account upgrade migrates each local feature repository', () async {
    final reminders = _Reminders();
    final music = _Music();
    final appData = _AppData();
    final calendar = _Calendar();
    final photos = _Photos();

    await GuestDataMigrationService(
      reminders: reminders,
      music: music,
      appData: appData,
      calendar: calendar,
      photos: photos,
    ).migrateToCurrentAccount();

    expect(reminders.called, isTrue);
    expect(music.called, isTrue);
    expect(appData.called, isTrue);
    expect(calendar.called, isTrue);
    expect(photos.called, isTrue);
  });
}
