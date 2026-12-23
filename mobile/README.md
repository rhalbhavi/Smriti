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

The project includes Flutter scaffolding for Android, iOS, web, Linux, macOS, and Windows. The bottom navigation provides Chat, Speak, and My Contacts; Family has no placeholder and can be added when its detection logic exists. Home, Reminders, Photos, Music, and Settings are direct top-bar destinations, with Settings at the far right. Calendar has been removed from navigation and the app screen flow. The shared shell and voice control stay visible while using these destinations.

## Current implementation status

- Language selection supports English, Hindi, Kannada, Telugu, Tamil, Malayalam, Marathi, Bengali, Gujarati, Punjabi, Urdu, Spanish, and French. Urdu uses Flutter's RTL localization direction.
- Home shows the local date, weather after requesting device location, the three most relevant upcoming reminder and medication items, an optional missed-call card only when an actual missed call is available, and session-only gentle recall suggestions when stories are saved. Small Moments opens the system/browser photo picker and shows the photos selected for that session as a swipeable slideshow.
- Memories supports creating, editing, searching, favouriting, and confirmed deletion of text stories for the current app session. It does not persist across restarts or attach photos.
- Photos is a direct top-bar destination. Adding photos to the Photos gallery is not currently offered. Small Moments uses a separate, user initiated device photo picker. People & Faces recognition is not implemented.
- My Contacts supports viewing and editing the contacts currently held by the app session. It does not persist or sync, and family sharing is not connected.
- Reminders has a standalone responsive screen with daily tasks, appointment and birthday events, optional location and people, annual birthday recurrence, configurable advance alerts, conditional medication schedules and user-confirmed medication logs, a combined chronological Upcoming list, editing, completion, deletion, and snoozing. Reminder and medication records are stored locally first and synced through owner-scoped Supabase tables when configured. Apply the new migration before cloud sync can work. Local notifications are scheduled on supported native platforms; browser notifications are not supported by the installed notification package. Device permission and operating-system scheduling policies can affect delivery.
- Music is a direct top-bar destination, but playback and playlists are not connected yet.
- Supabase bootstrap and email/password account UI are available when build-time credentials are provided. Reminders and medication data use the added owner-only tables. Medication sharing with caregivers, robust multi-device conflict resolution, and pending-operation sync while the app remains closed are not implemented.
- Gentle Recall is implemented as an optional, local feature across saved stories, Chat context, contact profiles, Photos, and Home. Prompts offer recognition, supported-recall, and open-question styles, plus hint, details, tell-a-story, chat, skip, and just-enjoy actions. Chat answers recall questions only from saved story text or explicitly confirmed context details. Generated prompts are validated by `GentleRecallService`; generated hints are discarded and rebuilt from verified local data.
- Talk still has no connected AI provider. General conversation falls back to an explicit placeholder. The app does not infer relationships, generate memory details, perform diagnosis, or score recall.
- Stories and other feature records remain in memory for the current app session. Family contributions are represented in the story model, but there is no family account permission or cloud sharing flow. Story entry is text based; users can use device keyboard dictation, but Smriti does not record audio.
- The persistent voice button is a UI state only; no microphone or speech recognition is configured.
- Authentication is optional. Story and contact storage, family sharing, general AI chat, and speech recognition are not connected.

Run `flutter analyze`, `flutter test`, and `flutter build web --release` from this directory for the checks used during development.

See [Gentle Recall implementation notes](docs/gentle_recall.md) for safety rules, feature coverage, and current limitations.
# Music API setup

Music search and metadata lookup call the Smriti backend using the signed-in Supabase session. Build the app with `--dart-define=SMRITI_API_BASE_URL=https://<your-smriti-api>` and configure `YOUTUBE_DATA_API_KEY`, `SUPABASE_URL`, and `SUPABASE_PUBLISHABLE_KEY` on the backend. Do not put the YouTube Data API key in Flutter build defines.

Apply `supabase/migrations/202612220004_music_library.sql` to enable per-account music library snapshot sync. Without Supabase sign-in, the library remains in local device storage. Web playback uses the official YouTube IFrame Player API; native playback opens the official YouTube app/site.
