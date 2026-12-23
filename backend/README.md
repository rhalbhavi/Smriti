# Smriti API foundation

## Local setup

```sh
cd backend
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
cp .env.example .env
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 .venv/bin/python -m pytest -q
.venv/bin/python -m uvicorn app.main:app --reload
```

The default `AI_PROVIDER=mock` is a deterministic demo provider and says so in its responses. `AI_PROVIDER=groq` requires `GROQ_API_KEY`; failures return an API error instead of a fabricated response. The Groq model and CORS origins are configurable via environment variables.

## API

- `GET /health` — reports service status and configured provider mode.
- `POST /v1/companion/chat` — accepts the current user message, a bounded conversation history, screen context, and explicitly supplied memory snippets. Requests default to no external processing consent. Memory matches are returned by local retrieval unless `allow_external_processing` is explicitly true.
- `POST /v1/actions/plan` — prepares central action intents and blocks consequential intents until explicit confirmation. It does not execute feature actions.
- `POST /v1/reminders/interpret` — extracts a conservative title and a common time phrase; it always requires confirmation and does not save reminders.
- `POST /v1/music/search` — searches YouTube videos by song/artist/style for a signed-in Supabase user.
- `POST /v1/music/videos` — resolves a public YouTube video ID to verified title, channel, and thumbnail metadata.
- `DELETE /v1/account` — validates the signed-in user's Supabase token, removes their Smriti private storage objects using a service-role-only RPC, then deletes the Auth user so foreign-key cascades remove cloud rows.

The companion/chat and action routes are still an API foundation and do not have authentication or durable chat storage. Music search and link metadata routes require a valid Supabase bearer session and have a small per-user in-process request limit.

## Music API configuration

Set these variables on the backend only:

- `YOUTUBE_DATA_API_KEY` — a YouTube Data API v3 key. Restrict the key to the YouTube Data API and to the backend's deployment IPs where possible.
- `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` — used to verify the caller's access token with Supabase Auth.
- `SUPABASE_SERVICE_ROLE_KEY` — enables the backend's six-hour scheduler to find playlists older than seven days and refresh them. Keep this secret on the backend only. The job preserves manual playlist entries and liked songs, stores generated IDs separately, and updates a snapshot only after YouTube searches succeed.
- `CORS_ORIGINS` — include the exact deployed Smriti web origin.

The web/mobile app needs `SMRITI_API_BASE_URL` at build time, pointing to this API. The Google API key is never sent to the app. `POST /v1/music/search` returns YouTube video results; `POST /v1/music/videos` validates a public video ID and returns metadata. Search results are cached in memory for five minutes. Apply a shared rate limiter and production hardening before running multiple public API workers.

The backend checks for stale favorite playlists every six hours. A playlist is refreshed only when it is at least seven days old and has explicit preferences to search. This job runs independently of whether the app is open. Each API instance runs the checker, so multi-worker deployments should run one worker or move the same refresh function behind a single scheduler to avoid duplicate YouTube quota use.

`DELETE /v1/account` requires the `202612230001_auth_profiles_and_sync.sql` migration and `SUPABASE_SERVICE_ROLE_KEY`. The service-role key stays on the backend. The migration grants its storage cleanup function only to Supabase's `service_role`; the Flutter app never receives that key.
