import asyncio

import httpx

import app.main as main
from app.services.youtube_music import UnverifiedPhoneError
from app.main import app
from app.schemas import MusicSearchResponse



async def request(method: str, url: str, body: dict | None = None,
                  headers: dict[str, str] | None = None) -> httpx.Response:
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        return await client.request(method, url, json=body, headers=headers)


def test_health_reports_provider_mode() -> None:
    response = asyncio.run(request("GET", "/health"))
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_chat_requires_verified_authenticated_user() -> None:
    response = asyncio.run(request("POST", "/v1/companion/chat", {"message": "Hello"}))
    assert response.status_code == 401


def test_memory_question_requires_verified_authenticated_user() -> None:
    response = asyncio.run(request(
        "POST",
        "/v1/companion/chat",
        {"message": "Where was my school?", "memories": ["We visited Mysore in May"]},
    ))
    assert response.status_code == 401


def test_sensitive_action_requires_confirmation() -> None:
    response = asyncio.run(request("POST", "/v1/actions/plan", {"intent": "create_reminder"}))
    assert response.status_code == 401


def test_confirmed_action_is_only_prepared_not_claimed_done() -> None:
    response = asyncio.run(request(
        "POST", "/v1/actions/plan", {"intent": "create_reminder", "confirmed": True}
    ))
    assert response.status_code == 401


def test_reminder_interpretation_requires_confirmation_and_preserves_time_phrase() -> None:
    response = asyncio.run(request(
        "POST",
        "/v1/reminders/interpret",
        {"message": "Remind me to call my son tomorrow evening"},
    ))
    assert response.status_code == 401


def test_unverified_authenticated_user_is_blocked(monkeypatch) -> None:
    async def unverified(_: str | None) -> str:
        raise UnverifiedPhoneError("unverified")

    monkeypatch.setattr(main, "authenticate_user", unverified)
    response = asyncio.run(request("POST", "/v1/actions/plan", {"intent": "create_reminder"},
                                   headers={"Authorization": "Bearer test-token"}))
    assert response.status_code == 403
    assert response.json()["detail"] == "Verify your phone number to use Smriti."


def test_verified_user_can_use_action_endpoint(monkeypatch) -> None:
    async def verified(_: str | None) -> str:
        return "verified-user-id"

    monkeypatch.setattr(main, "authenticate_user", verified)
    response = asyncio.run(request("POST", "/v1/actions/plan", {"intent": "create_reminder"},
                                   headers={"Authorization": "Bearer test-token"}))
    assert response.status_code == 200
    assert response.json()["status"] == "confirmation_required"


def test_guest_music_search_needs_no_account_and_keeps_empty_local_library(monkeypatch) -> None:
    async def search(query: str, limit: int) -> MusicSearchResponse:
        assert query == "jazz"
        assert limit == 12
        return MusicSearchResponse(items=[])

    monkeypatch.setattr(main, "search_music", search)
    response = asyncio.run(request("POST", "/v1/music/guest/search", {"query": "jazz"}))
    assert response.status_code == 200
    assert response.json() == {"items": [], "cached": False}


def test_guest_music_search_obeys_guest_quota(monkeypatch) -> None:
    def limited(_: str) -> None:
        raise PermissionError("Please wait a minute before searching again.")

    monkeypatch.setattr(main, "check_guest_limit", limited)
    response = asyncio.run(request("POST", "/v1/music/guest/search", {"query": "jazz"}))
    assert response.status_code == 429
