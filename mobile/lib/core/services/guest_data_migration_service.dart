import 'account_data_repository.dart';
import 'calendar_repository.dart';
import '../data/supabase_runtime.dart';
import 'face_grouping_service.dart';
import 'music_repository.dart';
import 'photo_library_repository.dart';
import 'reminder_repository.dart';

/// Copies locally stored Guest Mode progress into the authenticated account.
/// Source guest records remain on this device after migration.
class GuestDataMigrationService {
  GuestDataMigrationService({
    ReminderRepository? reminders,
    MusicRepository? music,
    AccountDataRepository? appData,
    CalendarRepository? calendar,
    PhotoLibraryRepository? photos,
    FaceGroupingService? faceGrouping,
  }) : _reminders = reminders ?? ReminderRepository(),
       _music = music ?? MusicRepository(),
       _appData = appData ?? AccountDataRepository(),
       _calendar = calendar ?? CalendarRepository(),
       _photos = photos ?? PhotoLibraryRepository(),
       _faceGrouping = faceGrouping ?? FaceGroupingService();

  final ReminderRepository _reminders;
  final MusicRepository _music;
  final AccountDataRepository _appData;
  final CalendarRepository _calendar;
  final PhotoLibraryRepository _photos;
  final FaceGroupingService _faceGrouping;

  Future<void> migrateToCurrentAccount() async {
    final ownerId = SupabaseRuntime.client?.auth.currentUser?.id;
    await Future.wait([
      _attempt(_reminders.migrateGuestDataToCurrentAccount),
      _attempt(_music.migrateGuestDataToCurrentAccount),
      _attempt(_appData.migrateGuestDataToCurrentAccount),
      _attempt(_calendar.migrateGuestDataToCurrentAccount),
      _attempt(_photos.migrateGuestDataToCurrentAccount),
      if (ownerId != null)
        _attempt(() => _faceGrouping.migrateGuestDataTo(ownerId)),
    ]);
  }

  Future<void> _attempt(Future<void> Function() migration) async {
    try {
      await migration();
    } catch (_) {
      // A feature's guest data remains local if its account copy is unavailable.
    }
  }
}
