from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware

from app.ai.providers import ProviderError, get_provider
from app.core.config import settings
from app.schemas import ActionRequest, ActionResponse, ChatRequest, ChatResponse, ReminderInterpretation
from app.services.actions import plan_action
from app.services.memory_retrieval import retrieve_memory
from app.services.reminders import interpret_reminder

app = FastAPI(title="Smriti API", version="0.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=list(settings.cors_origins),
    allow_credentials=False,
    allow_methods=["GET", "POST"],
    allow_headers=["Content-Type", "Authorization"],
)


@app.get("/health")
async def health() -> dict[str, str]:
    return {"status": "ok", "provider": settings.ai_provider}


@app.post("/v1/companion/chat", response_model=ChatResponse)
async def chat(request: ChatRequest) -> ChatResponse:
    try:
        provider = get_provider()
        matches = retrieve_memory(request.message, request.memories)
        message = request.message
        if not matches and any(
            word in request.message.casefold()
            for word in ("remember", "memory", "photo", "picture", "when", "where", "who")
        ):
            return ChatResponse(
                reply="I couldn’t find that in the memories you’ve saved here.",
                provider=provider.name,
                grounded_in_memories=False,
            )
        if matches and provider.name != "mock" and not request.allow_external_processing:
            return ChatResponse(
                reply="I found this in the memories you shared: " + "; ".join(matches),
                provider="local-retrieval",
                grounded_in_memories=True,
            )
        if matches:
            message = f"{message}\n\nRelevant saved memories supplied by the user:\n" + "\n".join(matches)
        reply = await provider.respond(message, request.history, request.screen_context)
        return ChatResponse(
            reply=reply,
            provider=provider.name,
            grounded_in_memories=bool(matches),
        )
    except ProviderError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@app.post("/v1/actions/plan", response_model=ActionResponse)
async def actions(request: ActionRequest) -> ActionResponse:
    return plan_action(request)


@app.post("/v1/reminders/interpret", response_model=ReminderInterpretation)
async def reminders_interpret(request: ChatRequest) -> ReminderInterpretation:
    return interpret_reminder(request.message)
