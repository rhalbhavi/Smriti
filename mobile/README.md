# Smriti Flutter app

## Run

```sh
cd mobile
flutter pub get
flutter run -d chrome
```

Without Supabase credentials, the app offers a clearly labelled local Guest mode. To enable real phone OTP, Google, Apple, account linking, profile sync, and account deletion, provide a project URL and publishable client key at build time:

```sh
flutter run -d chrome --dart-define=SUPABASE_URL=https://your-project.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

Never put a service-role key in the Flutter app. Apply the SQL migrations in `../supabase/migrations/` to the Supabase project before using cloud records.

## Authentication and account setup

- Phone number plus real SMS OTP is the main sign-in path. India (+91) is selected by default. Supabase sends and verifies the code; there are no app-defined codes. OTP autofill uses platform one-time-code autofill where available.
- Google and Apple use Supabase OAuth with PKCE and the `smriti://login-callback` mobile redirect. On web, the browser origin is used.
- In Account, a signed-in person can link Google or Apple, add/verify an email identity, change a phone number with an OTP, sign out on this device, revoke other sessions, and request account deletion.
- Supabase session JSON is stored with `flutter_secure_storage` (Keychain/Keystore on native; encrypted browser storage on supported secure web origins). Local feature caches are keyed by account ID so one signed-in account does not read another account's cache.
- Guest mode and its supported local records stay on the device. When a guest signs in, reminders, medication records, music, contacts, saved text stories, and chat threads are copied into the signed-in account while their guest copy is retained. Account data uses owner-scoped RLS. A local sign-out leaves other devices signed in.
- The profile setup asks for a display name, language, and optional birthday. Existing complete profiles skip setup. Profile pictures are stored in the private `smriti-avatars` bucket.

Before releasing, configure Supabase Auth in the project: enable Phone and connect a production SMS provider (such as Twilio, Vonage, or MessageBird); configure OTP and abuse/rate limits; enable Google and Apple and set their provider credentials; enable manual identity linking; add `smriti://login-callback` and the production web origin to Auth Redirect URLs. Configure each OAuth provider's callback to Supabase's `/auth/v1/callback` URL. Apply all SQL migrations in order. Set `SUPABASE_SERVICE_ROLE_KEY` only in the Smriti backend for account deletion; set `SMRITI_API_BASE_URL` in the Flutter build for that endpoint. Do not use test phone numbers or fixed OTPs in production.

Supabase project/provider credentials are not present in this workspace, so successful real SMS, Google, Apple, email verification, and deletion requests cannot be exercised here. The app does not simulate any of them.

The project includes Flutter scaffolding for Android, iOS, web, Linux, macOS, and Windows. The bottom navigation provides Chat, Speak, and My Contacts. Home, Reminders, Photos, Music, and Settings are direct top-bar destinations; Calendar and Family Circle are available from Settings. The shared shell and voice control stay visible while using these destinations.

## Current implementation status

- Language selection supports English, Hindi, Kannada, Telugu, Tamil, Malayalam, Marathi, Bengali, Gujarati, Punjabi, Urdu, Spanish, and French. Urdu uses Flutter's RTL localization direction.
- Home shows the local date, weather after requesting device location, the three most relevant upcoming reminder and medication items, an optional missed-call card only when an actual missed call is available, and session-only gentle recall suggestions when stories are saved. Small Moments opens the system/browser photo picker and shows the photos selected for that session as a swipeable slideshow.
- Memories supports creating, editing, searching, favouriting, and confirmed deletion of text stories. Stories sync through the owner-only app snapshot for signed-in users; guest stories are stored locally.
- Photos supports explicit gallery import, private per-user Storage uploads, local media copies on native platforms and browser IndexedDB, album membership, and user-confirmed People & Faces tags. Syncing confirmed identities has a separate opt-in and defaults off. It does not run face recognition. Guest photo records are copied to a new account without removing the guest copy.
- Calendar supports event create/edit/delete, local-first storage, account-scoped PostgreSQL sync, deletion tombstones, and Realtime refresh. Guest events are copied into an account at sign-in.
- Family Circle uses expiring one-use invite codes, explicit membership, leave/delete actions, and a separate RLS-protected shared-items table and Storage bucket. Stories, photos, and Calendar events can be shared only after the user chooses a circle and confirms the copy. Membership does not grant access to private reminders, medication records, chats, photos, or contacts.
- My Contacts supports viewing and editing contacts. Contacts sync through the owner-only app snapshot for signed-in users; guest contacts are stored locally.
- Reminders has a standalone responsive screen with daily tasks, appointment and birthday events, optional location and people, annual birthday recurrence, configurable advance alerts, conditional medication schedules and user-confirmed medication logs, a combined chronological Upcoming list, editing, completion, deletion, and snoozing. Reminder and medication records are stored locally first and synced through owner-scoped Supabase tables when configured. Apply the new migration before cloud sync can work. Local notifications are scheduled on supported native platforms; browser notifications are not supported by the installed notification package. Device permission and operating-system scheduling policies can affect delivery.
- Music search, official embedded playback, playlists, share records, group collections, and owner-scoped cloud snapshots are connected. Weekly favorites refresh requires the backend service-role configuration.
- Account-scoped reminders, medication schedules/logs, music, profiles, contacts, saved stories, chat threads, recall preferences, photos/albums, and Calendar events sync when migrations and Supabase configuration are present. Confirmed photo identities sync only after the user enables that option. Personal story, Calendar-event, and photo-metadata conflicts are preserved for an explicit user choice.
- Account deletion removes private photo/avatar objects through a service-role-only database function before deleting the Auth user. Current-device sign-out and other-session revocation are supported; Supabase does not provide device names for a full device inventory through this client flow.
- Gentle Recall is implemented as an optional, local feature across saved stories, Chat context, contact profiles, Photos, and Home. Prompts offer recognition, supported-recall, and open-question styles, plus hint, details, tell-a-story, chat, skip, and just-enjoy actions. Chat answers recall questions only from saved story text or explicitly confirmed context details. Generated prompts are validated by `GentleRecallService`; generated hints are discarded and rebuilt from verified local data.
- Talk still has no connected AI provider. General conversation falls back to an explicit placeholder. The app does not infer relationships, generate memory details, perform diagnosis, or score recall.
- Shared family stories are stored as separate copies under the circle's membership rules; editing the private original does not change the shared copy. Story entry is text based; users can use device keyboard dictation, but Smriti does not record audio.
- Voice input uses user-started platform speech recognition. General conversation still has no connected AI provider and uses an explicit placeholder.

Run `flutter analyze`, `flutter test`, and `flutter build web --release` from this directory for the checks used during development.

See [Gentle Recall implementation notes](docs/gentle_recall.md) for safety rules, feature coverage, and current limitations.
# Music API setup

Music search and metadata lookup call the Smriti backend using the signed-in Supabase session. Build the app with `--dart-define=SMRITI_API_BASE_URL=https://<your-smriti-api>` and configure `YOUTUBE_DATA_API_KEY`, `SUPABASE_URL`, and `SUPABASE_PUBLISHABLE_KEY` on the backend. Do not put the YouTube Data API key in Flutter build defines.

Apply `supabase/migrations/202612220004_music_library.sql` to enable per-account music library snapshot sync. Without Supabase sign-in, the library remains in local device storage. Web and Android/iOS/macOS playback use YouTube's official embedded player where supported; Linux and Windows open the official YouTube app/site.
