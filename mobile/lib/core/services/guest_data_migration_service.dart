import 'music_repository.dart';
import 'reminder_repository.dart';
import 'account_data_repository.dart';
import 'calendar_repository.dart';
import 'photo_library_repository.dart';

class GuestDataMigrationService {
  GuestDataMigrationService({
    ReminderRepository? reminders,
    MusicRepository? music,
    AccountDataRepository? appData,
    CalendarRepository? calendar,
    PhotoLibraryRepository? photos,
  })  : _reminders = reminders ?? ReminderRepository(),
        _music = music ?? MusicRepository(),
        _appData = appData ?? AccountDataRepository(),
        _calendar = calendar ?? CalendarRepository(),
        _photos = photos ?? PhotoLibraryRepository();

  final ReminderRepository _reminders;
  final MusicRepository _music;
  final AccountDataRepository _appData;
  final CalendarRepository _calendar;
  final PhotoLibraryRepository _photos;

  /// Existing local data remains available even if cloud sync is unavailable.
  Future<void> migrateToCurrentAccount() async {
    await Future.wait([
      _reminders.migrateGuestDataToCurrentAccount(),
      _music.migrateGuestDataToCurrentAccount(),
      _appData.migrateGuestDataToCurrentAccount(),
      _calendar.migrateGuestDataToCurrentAccount(),
      _photos.migrateGuestDataToCurrentAccount(),
    ]);
  }
}
