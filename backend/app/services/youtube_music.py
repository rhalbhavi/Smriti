from __future__ import annotations

import time
from datetime import datetime, timedelta, timezone
from collections import defaultdict, deque
from uuid import uuid4

import logging
import re
import httpx

from app.core.config import settings

logger = logging.getLogger(__name__)
from app.schemas import MusicSearchResponse, MusicVideo

YOUTUBE_API = "https://youtube.googleapis.com/youtube/v3"
_cache: dict[tuple[str, int], tuple[float, list[MusicVideo]]] = {}
_requests: dict[str, deque[float]] = defaultdict(deque)


class MusicApiError(Exception):
    pass


class UnverifiedPhoneError(PermissionError):
    pass


async def authenticate_user(access_token: str | None) -> str:
    if not access_token:
        raise PermissionError("Sign in to use Smara.")
    if not settings.supabase_url or not settings.supabase_publishable_key:
        raise MusicApiError("Supabase authentication is not configured on the API.")
    try:
        async with httpx.AsyncClient(timeout=8) as client:
            response = await client.get(
                f"{settings.supabase_url.rstrip('/')}/auth/v1/user",
                headers={
                    "apikey": settings.supabase_publishable_key,
                    "Authorization": f"Bearer {access_token}",
                },
            )
        if response.status_code != 200:
            raise PermissionError("Your session has expired. Sign in again.")
        user = response.json()
        user_id = user.get("id")
        if not isinstance(user_id, str) or not user_id:
            raise PermissionError("Your session could not be verified.")
        if not user.get("phone_confirmed_at"):
            raise UnverifiedPhoneError("Verify your phone number to use Smara.")
        return user_id
    except (httpx.HTTPError, ValueError) as exc:
        raise MusicApiError("Could not verify your account right now.") from exc


def check_user_limit(user_id: str) -> None:
    now = time.monotonic()
    calls = _requests[user_id]
    while calls and calls[0] < now - 60:
        calls.popleft()
    if len(calls) >= 20:
        raise PermissionError("Please wait a minute before searching again.")
    calls.append(now)


def check_guest_limit(client_ip: str) -> None:
    """Apply a short in-memory quota to stateless guest music lookups."""
    check_user_limit(f"guest:{client_ip}")


def _duration_seconds(value: str | None) -> int | None:
    if not value:
        return None
    match = re.fullmatch(
        r"PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?", value
    )
    if match is None:
        return None
    hours, minutes, seconds = (int(part or 0) for part in match.groups())
    return hours * 3600 + minutes * 60 + seconds


def _video(row: dict) -> MusicVideo | None:
    raw_id = row.get("id")
    video_id = raw_id.get("videoId") if isinstance(raw_id, dict) else raw_id
    snippet = row.get("snippet") or {}
    if not isinstance(video_id, str) or len(video_id) != 11:
        return None
    thumbnails = snippet.get("thumbnails") or {}
    image = thumbnails.get("medium") or thumbnails.get("high") or thumbnails.get("default") or {}
    return MusicVideo(
        video_id=video_id,
        title=snippet.get("title") or "Untitled video",
        artist=snippet.get("channelTitle") or "",
        thumbnail_url=image.get("url") or f"https://i.ytimg.com/vi/{video_id}/hqdefault.jpg",
        video_url=f"https://www.youtube.com/watch?v={video_id}",
        duration_seconds=_duration_seconds(
            (row.get("contentDetails") or {}).get("duration")
        ),
    )


async def search_music(query: str, limit: int) -> MusicSearchResponse:
    if not settings.youtube_data_api_key:
        raise MusicApiError("YouTube search is not configured on the API.")
    key = (" ".join(query.casefold().split()), limit)
    cached = _cache.get(key)
    if cached and cached[0] > time.monotonic():
        return MusicSearchResponse(items=cached[1], cached=True)
    params = {
        "part": "snippet",
        "q": query,
        "type": "video",
        "videoCategoryId": "10",
        "maxResults": limit,
        "safeSearch": "moderate",
        "key": settings.youtube_data_api_key,
    }
    try:
        async with httpx.AsyncClient(timeout=12) as client:
            response = await client.get(f"{YOUTUBE_API}/search", params=params)
        response.raise_for_status()
        items = [item for row in response.json().get("items", []) if (item := _video(row))]
        if items:
            try:
                async with httpx.AsyncClient(timeout=12) as client:
                    details = await client.get(
                        f"{YOUTUBE_API}/videos",
                        params={
                            "part": "contentDetails",
                            "id": ",".join(item.video_id for item in items),
                            "key": settings.youtube_data_api_key,
                        },
                    )
                details.raise_for_status()
                durations = {
                    row["id"]: _duration_seconds(
                        (row.get("contentDetails") or {}).get("duration")
                    )
                    for row in details.json().get("items", [])
                }
                items = [
                    item.model_copy(
                        update={"duration_seconds": durations.get(item.video_id)}
                    )
                    for item in items
                ]
            except (httpx.HTTPError, ValueError):
                pass
    except (httpx.HTTPError, ValueError) as exc:
        raise MusicApiError("YouTube search is unavailable right now.") from exc
    _cache[key] = (time.monotonic() + 300, items)
    if len(_cache) > 300:
        expired = [cache_key for cache_key, value in _cache.items() if value[0] <= time.monotonic()]
        for cache_key in expired:
            _cache.pop(cache_key, None)
    return MusicSearchResponse(items=items)


async def get_music_video(video_id: str) -> MusicVideo | None:
    if not settings.youtube_data_api_key:
        raise MusicApiError("YouTube metadata lookup is not configured on the API.")
    try:
        async with httpx.AsyncClient(timeout=12) as client:
            response = await client.get(
                f"{YOUTUBE_API}/videos",
                params={
                    "part": "snippet,status,contentDetails",
                    "id": video_id,
                    "key": settings.youtube_data_api_key,
                },
            )
        response.raise_for_status()
        rows = response.json().get("items", [])
    except (httpx.HTTPError, ValueError) as exc:
        raise MusicApiError("YouTube could not verify that song link.") from exc
    if not rows or (rows[0].get("status") or {}).get("privacyStatus") != "public":
        return None
    return _video(rows[0])


async def refresh_favorite_snapshot(state: dict) -> dict | None:
    """Build a weekly playlist update while preserving user-owned entries."""
    preferences = [value for value in state.get("preferences", []) if isinstance(value, str) and value.strip()]
    if not preferences:
        return None
    playlists = state.get("playlists")
    if not isinstance(playlists, list):
        playlists = []
    favorite = next((row for row in playlists if isinstance(row, dict) and row.get("is_favorite")), None)
    now = datetime.now(timezone.utc)
    if favorite:
        previous = favorite.get("last_refreshed_at")
        try:
            last_refresh = datetime.fromisoformat(previous.replace("Z", "+00:00"))
            if now - last_refresh < timedelta(days=7):
                return None
        except (AttributeError, TypeError, ValueError):
            pass

    items = state.get("items") if isinstance(state.get("items"), list) else []
    known = {row.get("video_id") for row in items if isinstance(row, dict)}
    liked = set(state.get("liked_video_ids", []))
    old_ids = favorite.get("video_ids", []) if favorite else []
    old_auto = set(favorite.get("auto_recommended_video_ids", [])) if favorite else set()
    manual_ids = list(dict.fromkeys(video_id for video_id in old_ids if video_id not in old_auto))

    results: list[MusicVideo] = []
    for preference in preferences[:8]:
        results.extend((await search_music(preference.strip(), 10)).items)
    if not results:
        return None
    candidates: list[MusicVideo] = []
    seen = set(manual_ids) | liked
    for item in results:
        if item.video_id in seen:
            continue
        seen.add(item.video_id)
        candidates.append(item)
        if len(candidates) >= 24:
            break

    preserved_likes = [video_id for video_id in liked if video_id in known or video_id in {item.video_id for item in results}]
    video_ids = list(dict.fromkeys([*manual_ids, *preserved_likes, *(item.video_id for item in candidates)]))
    if favorite is None:
        favorite = {
            "id": str(uuid4()),
            "name": "My Favorite Songs",
            "description": "Songs I enjoy, brought together in one place.",
            "is_favorite": True,
        }
        playlists.append(favorite)
    favorite["video_ids"] = video_ids
    favorite["auto_recommended_video_ids"] = [item.video_id for item in candidates]
    favorite["updated_at"] = now.isoformat()
    favorite["last_refreshed_at"] = now.isoformat()
    for item in candidates:
        if item.video_id not in known:
            items.append({
                "video_id": item.video_id,
                "title": item.title,
                "artist": item.artist,
                "thumbnail_url": item.thumbnail_url,
                "language": "",
                "genre": "",
                "added_at": now.isoformat(),
            })
    state["items"] = items
    state["playlists"] = playlists
    return state


async def refresh_stale_favorite_snapshots() -> int:
    """Refresh eligible accounts; failures leave each prior snapshot intact."""
    if not (settings.supabase_url and settings.supabase_service_role_key):
        return 0
    base = settings.supabase_url.rstrip("/")
    headers = {
        "apikey": settings.supabase_service_role_key,
        "Authorization": f"Bearer {settings.supabase_service_role_key}",
        "Content-Type": "application/json",
        "Prefer": "return=minimal",
    }
    refreshed = 0
    async with httpx.AsyncClient(timeout=30) as client:
        response = await client.get(
            f"{base}/rest/v1/music_library_snapshots",
            params={"select": "owner_id,state", "order": "owner_id"},
            headers=headers,
        )
        response.raise_for_status()
        for row in response.json():
            owner_id, state = row.get("owner_id"), row.get("state")
            if not isinstance(owner_id, str) or not isinstance(state, dict):
                continue
            try:
                updated = await refresh_favorite_snapshot(dict(state))
                if updated is None:
                    continue
                saved = await client.patch(
                    f"{base}/rest/v1/music_library_snapshots",
                    params={"owner_id": f"eq.{owner_id}"},
                    headers=headers,
                    json={"state": updated, "updated_at": datetime.now(timezone.utc).isoformat()},
                )
                saved.raise_for_status()
                refreshed += 1
            except (httpx.HTTPError, MusicApiError, ValueError, TypeError):
                # A single account's missing preference or transient API error
                # must not interrupt the weekly refresh for other accounts.
                continue
    return refreshed


async def delete_user_account(user_id: str) -> None:
    """Remove user data and notify owners of Circles the user belonged to."""
    if not (settings.supabase_url and settings.supabase_service_role_key):
        raise MusicApiError("Account deletion is not configured on the API.")
    base = settings.supabase_url.rstrip("/")
    admin_headers = {
        "apikey": settings.supabase_service_role_key,
        "Authorization": f"Bearer {settings.supabase_service_role_key}",
        "Content-Type": "application/json",
    }
    async with httpx.AsyncClient(timeout=30) as client:
        circle_rows: list[dict] = []
        try:
            memberships = await client.get(
                f"{base}/rest/v1/family_circle_members",
                headers=admin_headers,
                params={
                    "user_id": f"eq.{user_id}",
                    "select": "circle:family_circles(id,name,owner_id)",
                },
            )
            memberships.raise_for_status()
            circle_rows = [
                row["circle"]
                for row in memberships.json()
                if isinstance(row, dict) and isinstance(row.get("circle"), dict)
            ]
        except (httpx.HTTPError, ValueError, TypeError):
            logger.warning("Could not read Circle membership before account deletion")

        deleted_name = "A Circle member"
        try:
            profile = await client.get(
                f"{base}/rest/v1/profiles",
                headers=admin_headers,
                params={"id": f"eq.{user_id}", "select": "display_name", "limit": "1"},
            )
            profile.raise_for_status()
            profiles = profile.json()
            if profiles and profiles[0].get("display_name"):
                deleted_name = str(profiles[0]["display_name"]).strip() or deleted_name
        except (httpx.HTTPError, ValueError, TypeError, IndexError):
            pass

        circle_owners: dict[str, dict[str, str]] = {}
        for circle in circle_rows:
            owner_id = circle.get("owner_id")
            if not owner_id or owner_id == user_id:
                continue
            owner = circle_owners.setdefault(str(owner_id), {"circles": ""})
            circle_name = str(circle.get("name") or "your Circle")
            owner["circles"] = ", ".join(filter(None, [owner["circles"], circle_name]))
        owner_phones: dict[str, str] = {}
        for owner_id in circle_owners:
            try:
                owner_response = await client.get(
                    f"{base}/auth/v1/admin/users/{owner_id}", headers=admin_headers
                )
                owner_response.raise_for_status()
                phone = owner_response.json().get("phone")
                if isinstance(phone, str) and phone:
                    owner_phones[owner_id] = phone
            except (httpx.HTTPError, ValueError, TypeError):
                logger.warning("Could not load Circle owner phone for deletion notice")

        removed = await client.post(
            f"{base}/rest/v1/rpc/delete_smriti_user_storage",
            headers=admin_headers,
            json={"user_to_delete": user_id},
        )
        removed.raise_for_status()
        response = await client.delete(
            f"{base}/auth/v1/admin/users/{user_id}",
            headers=admin_headers,
        )
        response.raise_for_status()

        for owner_id, owner in circle_owners.items():
            circle_names = owner["circles"]
            body = (
                f"{deleted_name} deleted their Smara account. Their access to "
                f"{circle_names} has ended."
            )
            try:
                saved = await client.post(
                    f"{base}/rest/v1/app_notifications",
                    headers={**admin_headers, "Prefer": "return=minimal"},
                    json={
                        "recipient_id": owner_id,
                        "notification_type": "circle_member_account_deleted",
                        "title": "A Circle member deleted their account",
                        "body": body,
                    },
                )
                saved.raise_for_status()
            except httpx.HTTPError:
                logger.exception("Could not save Circle account deletion notification")

            if not (
                settings.twilio_account_sid
                and settings.twilio_auth_token
                and settings.twilio_from_number
                and owner_id in owner_phones
            ):
                continue
            try:
                sms = await client.post(
                    f"https://api.twilio.com/2010-04-01/Accounts/{settings.twilio_account_sid}/Messages.json",
                    auth=(settings.twilio_account_sid, settings.twilio_auth_token),
                    data={
                        "From": settings.twilio_from_number,
                        "To": owner_phones[owner_id],
                        "Body": body,
                    },
                )
                sms.raise_for_status()
            except httpx.HTTPError:
                logger.exception("Could not send Circle account deletion SMS")
