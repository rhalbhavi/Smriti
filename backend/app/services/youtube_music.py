from __future__ import annotations

import time
from datetime import datetime, timedelta, timezone
from collections import defaultdict, deque
from uuid import uuid4

import httpx

from app.core.config import settings
from app.schemas import MusicSearchResponse, MusicVideo

YOUTUBE_API = "https://youtube.googleapis.com/youtube/v3"
_cache: dict[tuple[str, int], tuple[float, list[MusicVideo]]] = {}
_requests: dict[str, deque[float]] = defaultdict(deque)


class MusicApiError(Exception):
    pass


async def authenticate_user(access_token: str | None) -> str:
    if not settings.supabase_url or not settings.supabase_publishable_key:
        raise MusicApiError("Supabase authentication is not configured on the API.")
    if not access_token:
        raise PermissionError("Sign in to search music.")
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
        user_id = response.json().get("id")
        if not isinstance(user_id, str) or not user_id:
            raise PermissionError("Your session could not be verified.")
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
                    "part": "snippet,status",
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
    """Remove private uploaded files before deleting the cascading auth row."""
    if not (settings.supabase_url and settings.supabase_service_role_key):
        raise MusicApiError("Account deletion is not configured on the API.")
    base = settings.supabase_url.rstrip("/")
    admin_headers = {
        "apikey": settings.supabase_service_role_key,
        "Authorization": f"Bearer {settings.supabase_service_role_key}",
        "Content-Type": "application/json",
    }
    async with httpx.AsyncClient(timeout=30) as client:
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
