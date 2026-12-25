from abc import ABC, abstractmethod

from app.schemas import ChatMessage


class ProviderError(RuntimeError):
    """Raised when an on-device model is not available to the API process."""


class CompanionProvider(ABC):
    name: str

    @abstractmethod
    async def respond(
        self, message: str, history: list[ChatMessage], context: str | None
    ) -> str:
        raise NotImplementedError


class LocalOnlyProvider(CompanionProvider):
    """The server never performs AI inference or forwards chat to a vendor."""

    name = "local-on-device"

    async def respond(
        self, message: str, history: list[ChatMessage], context: str | None
    ) -> str:
        raise ProviderError(
            "Local language-model inference is not configured in this API. "
            "Use a compatible on-device model in the Smriti app."
        )


def get_provider() -> CompanionProvider:
    return LocalOnlyProvider()
