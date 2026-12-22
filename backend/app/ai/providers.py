from abc import ABC, abstractmethod

import httpx

from app.core.config import settings
from app.schemas import ChatMessage


class ProviderError(RuntimeError):
    """Raised when an explicitly configured provider cannot answer."""


class CompanionProvider(ABC):
    name: str

    @abstractmethod
    async def respond(
        self, message: str, history: list[ChatMessage], context: str | None
    ) -> str:
        raise NotImplementedError


class MockProvider(CompanionProvider):
    name = "mock"

    async def respond(
        self, message: str, history: list[ChatMessage], context: str | None
    ) -> str:
        text = message.strip()
        return (
            f"I’m here with you. You said: “{text}”. "
            "This is a demo reply; connect an AI provider for a generated response."
        )


class GroqProvider(CompanionProvider):
    name = "groq"

    def __init__(self, api_key: str, model: str) -> None:
        self._api_key = api_key
        self._model = model

    async def respond(
        self, message: str, history: list[ChatMessage], context: str | None
    ) -> str:
        messages: list[dict[str, str]] = [
            {
                "role": "system",
                "content": (
                    "You are Smriti, a warm, patient, respectful companion. "
                    "Never invent personal facts or medical claims. Say when you do not know. "
                    f"Current screen context: {context or 'not provided'}."
                ),
            }
        ]
        messages.extend(item.model_dump() for item in history)
        messages.append({"role": "user", "content": message})
        try:
            async with httpx.AsyncClient(timeout=20) as client:
                response = await client.post(
                    "https://api.groq.com/openai/v1/chat/completions",
                    headers={"Authorization": f"Bearer {self._api_key}"},
                    json={"model": self._model, "messages": messages, "temperature": 0.4},
                )
                response.raise_for_status()
                content = response.json()["choices"][0]["message"]["content"]
                if not isinstance(content, str) or not content.strip():
                    raise ProviderError("AI provider returned an empty response")
                return content.strip()
        except (httpx.HTTPError, KeyError, IndexError, TypeError) as exc:
            raise ProviderError("AI provider is unavailable") from exc


def get_provider() -> CompanionProvider:
    if settings.ai_provider == "mock":
        return MockProvider()
    if settings.ai_provider == "groq" and settings.groq_api_key:
        return GroqProvider(settings.groq_api_key, settings.groq_model)
    raise ProviderError(
        f"AI provider '{settings.ai_provider}' is not configured. Set AI_PROVIDER=mock or configure a provider key."
    )
