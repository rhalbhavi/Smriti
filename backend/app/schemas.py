from typing import Literal

from pydantic import BaseModel, Field


class ChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=4000)


class ChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=4000)
    history: list[ChatMessage] = Field(default_factory=list, max_length=30)
    screen_context: str | None = Field(default=None, max_length=80)
    memories: list[str] = Field(default_factory=list, max_length=50)
    allow_external_processing: bool = False


class ChatResponse(BaseModel):
    reply: str
    provider: str
    grounded_in_memories: bool = False


class ActionRequest(BaseModel):
    intent: str = Field(min_length=1, max_length=80)
    payload: dict[str, str | int | bool | None] = Field(default_factory=dict)
    confirmed: bool = False


class ActionResponse(BaseModel):
    status: Literal["prepared", "confirmation_required", "completed"]
    intent: str
    message: str


class ReminderInterpretation(BaseModel):
    title: str
    time_phrase: str | None = None
    needs_clarification: bool = False
    requires_confirmation: bool = True


class MusicSearchRequest(BaseModel):
    query: str = Field(min_length=2, max_length=120)
    limit: int = Field(default=12, ge=1, le=25)


class MusicVideoRequest(BaseModel):
    video_id: str = Field(pattern=r"^[A-Za-z0-9_-]{11}$")


class MusicVideo(BaseModel):
    video_id: str
    title: str
    artist: str
    thumbnail_url: str
    video_url: str
    duration_seconds: int | None = None


class MusicSearchResponse(BaseModel):
    items: list[MusicVideo]
    cached: bool = False
