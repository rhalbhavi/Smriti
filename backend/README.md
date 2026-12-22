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

This API foundation has no authentication, durable chat history, database, rate limiter, or production deployment configuration yet. Do not expose it publicly until those controls are added.
