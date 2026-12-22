import asyncio

import httpx

from app.main import app



async def request(method: str, url: str, body: dict | None = None) -> httpx.Response:
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        return await client.request(method, url, json=body)


def test_health_reports_provider_mode() -> None:
    response = asyncio.run(request("GET", "/health"))
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_mock_chat_is_explicit_about_demo_mode() -> None:
    response = asyncio.run(request("POST", "/v1/companion/chat", {"message": "Hello"}))
    assert response.status_code == 200
    assert response.json()["provider"] == "mock"
    assert "demo reply" in response.json()["reply"]


def test_memory_question_with_no_match_does_not_invent() -> None:
    response = asyncio.run(request(
        "POST",
        "/v1/companion/chat",
        {"message": "Where was my school?", "memories": ["We visited Mysore in May"]},
    ))
    assert response.status_code == 200
    assert "couldn’t find" in response.json()["reply"]


def test_sensitive_action_requires_confirmation() -> None:
    response = asyncio.run(request("POST", "/v1/actions/plan", {"intent": "create_reminder"}))
    assert response.status_code == 200
    assert response.json()["status"] == "confirmation_required"


def test_confirmed_action_is_only_prepared_not_claimed_done() -> None:
    response = asyncio.run(request(
        "POST", "/v1/actions/plan", {"intent": "create_reminder", "confirmed": True}
    ))
    assert response.json()["status"] == "prepared"
    assert "ready" in response.json()["message"]


def test_reminder_interpretation_requires_confirmation_and_preserves_time_phrase() -> None:
    response = asyncio.run(request(
        "POST",
        "/v1/reminders/interpret",
        {"message": "Remind me to call my son tomorrow evening"},
    ))
    assert response.status_code == 200
    assert response.json() == {
        "title": "call my son",
        "time_phrase": "tomorrow evening",
        "needs_clarification": False,
        "requires_confirmation": True,
    }
