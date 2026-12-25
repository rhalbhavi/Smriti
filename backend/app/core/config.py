from dataclasses import dataclass
import os
from pathlib import Path

from dotenv import load_dotenv


# Load the backend-local development config when present. Deployed environments
# can continue to provide the same settings through their environment directly.
load_dotenv(Path(__file__).resolve().parents[2] / ".env")


@dataclass(frozen=True)
class Settings:
    youtube_data_api_key: str | None = os.getenv("YOUTUBE_DATA_API_KEY") or None
    supabase_url: str | None = os.getenv("SUPABASE_URL") or None
    supabase_publishable_key: str | None = os.getenv("SUPABASE_PUBLISHABLE_KEY") or None
    supabase_service_role_key: str | None = os.getenv("SUPABASE_SERVICE_ROLE_KEY") or None
    twilio_account_sid: str | None = os.getenv("TWILIO_ACCOUNT_SID") or None
    twilio_auth_token: str | None = os.getenv("TWILIO_AUTH_TOKEN") or None
    twilio_from_number: str | None = os.getenv("TWILIO_FROM_NUMBER") or None
    cors_origins: tuple[str, ...] = tuple(
        item.strip()
        for item in os.getenv(
            "CORS_ORIGINS", "http://localhost:5173,http://localhost:8080"
        ).split(",")
        if item.strip()
    )


settings = Settings()
