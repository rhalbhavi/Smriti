# Smriti Flutter app

## Run

```sh
cd mobile
flutter pub get
flutter run -d chrome
```

Supabase is optional in local demo mode. To enable its account client, provide a project URL and publishable client key at build time:

```sh
flutter run -d chrome --dart-define=SUPABASE_URL=https://your-project.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

Never put a service-role key in the Flutter app. Apply the SQL migrations in `../supabase/migrations/` to the Supabase project before using cloud records.

The project includes Flutter scaffolding for Android, iOS, web, Linux, macOS, and Windows. The bottom navigation has exactly three primary destinations: Home, Chat, and My Contacts. Calendar, Reminders, Photos, and Settings are direct top-bar destinations, with Settings at the far right. The shared shell and voice control stay visible while using these destinations.

## Current implementation status

- Language selection supports English, Hindi, Kannada, Telugu, Tamil, Malayalam, Marathi, Bengali, Gujarati, Punjabi, Urdu, Spanish, and French. Urdu uses Flutter's RTL localization direction.
- Home shows the local date and calm empty state; it does not yet load account data.
- Memories supports create, edit, search, favourite, and confirmed delete for the current app session. It does not yet persist across restarts or attach photos.
- Photos provides a separate gallery, selected image import, album create/rename/delete, a zoomable viewer, manual person tags, and year collections. Photo metadata remains session-only, face detection is not implemented, and the year grouping currently uses the date the image was added.
- My Contacts supports adding, editing, searching, and confirmed deletion for the current app session. It does not yet persist or sync.
- Calendar supports creating and deleting dated events. Reminders supports adding, completing, and deleting items. Both currently retain data only for the current app session.
- Supabase bootstrap and email/password account UI are available when build-time credentials are provided. Feature screens are not yet connected to durable Supabase repositories.
- Talk is a UI foundation. The persistent voice button is a UI state only; no microphone, speech recognition, or backend connection is configured.
- Authentication, account sync, notifications, and cloud storage are not connected.

Run `flutter analyze`, `flutter test`, and `flutter build web --release` from this directory for the checks used during development.
