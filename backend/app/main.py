import asyncio
import logging
from contextlib import asynccontextmanager, suppress

from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware

from app.ai.providers import ProviderError, get_provider
from app.core.config import settings
from app.schemas import (ActionRequest, ActionResponse, ChatRequest, ChatResponse,
                         MusicSearchRequest, MusicSearchResponse, MusicVideoRequest,
                         MusicVideo, ReminderInterpretation)
from app.services.actions import plan_action
from app.services.memory_retrieval import retrieve_memory
from app.services.reminders import interpret_reminder
from app.services.youtube_music import (MusicApiError, authenticate_user,
                                        check_guest_limit, check_user_limit, get_music_video,
                                        delete_user_account,
                                        refresh_stale_favorite_snapshots,
                                        search_music, UnverifiedPhoneError)

logger = logging.getLogger(__name__)


async def _weekly_music_refresh_loop() -> None:
    while True:
        try:
            count = await refresh_stale_favorite_snapshots()
            if count:
                logger.info("Refreshed weekly favorite playlists for %s accounts", count)
        except Exception:
            logger.exception("Weekly favorite playlist refresh failed")
        await asyncio.sleep(6 * 60 * 60)


@asynccontextmanager
async def lifespan(_: FastAPI):
    task = asyncio.create_task(_weekly_music_refresh_loop())
    try:
        yield
    finally:
        task.cancel()
        with suppress(asyncio.CancelledError):
            await task


app = FastAPI(title="Smriti API", version="0.1.0", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=list(settings.cors_origins),
    allow_credentials=False,
    allow_methods=["GET", "POST", "DELETE"],
    allow_headers=["Content-Type", "Authorization"],
)


@app.get("/health")
async def health() -> dict[str, str]:
    return {"status": "ok", "provider": "local-on-device-client"}


@app.post("/v1/companion/chat", response_model=ChatResponse)
async def chat(
    request: ChatRequest,
    authorization: str | None = Header(default=None),
) -> ChatResponse:
    await _verified_user(authorization)
    try:
        provider = get_provider()
        matches = retrieve_memory(request.message, request.memories)
        if not matches and any(
            word in request.message.casefold()
            for word in ("remember", "memory", "photo", "picture", "when", "where", "who")
        ):
            return ChatResponse(
                reply="I couldn’t find that in the memories you’ve saved here.",
                provider=provider.name,
                grounded_in_memories=False,
            )
        if matches:
            return ChatResponse(
                reply="I found this in the memories you shared: " + "; ".join(matches),
                provider="local-retrieval",
                grounded_in_memories=True,
            )
        reply = await provider.respond(
            request.message, request.history, request.screen_context
        )
        return ChatResponse(
            reply=reply,
            provider=provider.name,
            grounded_in_memories=bool(matches),
        )
    except ProviderError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.post("/v1/actions/plan", response_model=ActionResponse)
async def actions(
    request: ActionRequest,
    authorization: str | None = Header(default=None),
) -> ActionResponse:
    await _verified_user(authorization)
    return plan_action(request)


@app.post("/v1/reminders/interpret", response_model=ReminderInterpretation)
async def reminders_interpret(
    request: ChatRequest,
    authorization: str | None = Header(default=None),
) -> ReminderInterpretation:
    await _verified_user(authorization)
    return interpret_reminder(request.message)


async def _music_user(authorization: str | None) -> str:
    return await _verified_user(authorization)


async def _verified_user(authorization: str | None) -> str:
    token = authorization.removeprefix("Bearer ").strip() if authorization else None
    try:
        return await authenticate_user(token)
    except UnverifiedPhoneError as exc:
        raise HTTPException(status_code=403, detail="Verify your phone number to use Smriti.") from exc
    except PermissionError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc
    except MusicApiError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.post("/v1/music/search", response_model=MusicSearchResponse)
async def music_search(
    request: MusicSearchRequest,
    authorization: str | None = Header(default=None),
) -> MusicSearchResponse:
    user_id = await _music_user(authorization)
    try:
        check_user_limit(user_id)
        return await search_music(request.query.strip(), request.limit)
    except PermissionError as exc:
        raise HTTPException(status_code=429, detail=str(exc)) from exc
    except MusicApiError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.post("/v1/music/videos", response_model=MusicVideo | None)
async def music_video(
    request: MusicVideoRequest,
    authorization: str | None = Header(default=None),
) -> MusicVideo | None:
    user_id = await _music_user(authorization)
    try:
        check_user_limit(user_id)
        return await get_music_video(request.video_id)
    except PermissionError as exc:
        raise HTTPException(status_code=429, detail=str(exc)) from exc
    except MusicApiError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.post("/v1/music/guest/search", response_model=MusicSearchResponse)
async def guest_music_search(
    request: MusicSearchRequest,
    client_request: Request,
) -> MusicSearchResponse:
    """Search public music metadata without creating or syncing an account."""
    try:
        check_guest_limit(client_request.client.host if client_request.client else "unknown")
        return await search_music(request.query.strip(), request.limit)
    except PermissionError as exc:
        raise HTTPException(status_code=429, detail=str(exc)) from exc
    except MusicApiError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.post("/v1/music/guest/videos", response_model=MusicVideo | None)
async def guest_music_video(
    request: MusicVideoRequest,
    client_request: Request,
) -> MusicVideo | None:
    """Resolve public video metadata with the same guest quota as search."""
    try:
        check_guest_limit(client_request.client.host if client_request.client else "unknown")
        return await get_music_video(request.video_id)
    except PermissionError as exc:
        raise HTTPException(status_code=429, detail=str(exc)) from exc
    except MusicApiError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.delete("/v1/account")
async def delete_account(
    authorization: str | None = Header(default=None),
) -> dict[str, str]:
    user_id = await _music_user(authorization)
    try:
        await delete_user_account(user_id)
        return {"status": "deleted"}
    except MusicApiError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(
            status_code=502,
            detail="Account data could not be deleted yet. No account deletion was confirmed.",
        ) from exc
