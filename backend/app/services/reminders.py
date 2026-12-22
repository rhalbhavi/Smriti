import re

from app.schemas import ReminderInterpretation

_REMINDER_PREFIX = re.compile(r"^\s*(?:please\s+)?remind\s+me\s+to\s+", re.IGNORECASE)
_TIME_PHRASES = (
    "tomorrow morning",
    "tomorrow afternoon",
    "tomorrow evening",
    "tomorrow",
    "tonight",
    "this evening",
    "next week",
    "next monday",
    "next tuesday",
    "next wednesday",
    "next thursday",
    "next friday",
    "next saturday",
    "next sunday",
)


def interpret_reminder(text: str) -> ReminderInterpretation:
    body = _REMINDER_PREFIX.sub("", text, count=1).strip().rstrip(".!?")
    phrase = None
    title = body
    folded = body.casefold()
    for candidate in _TIME_PHRASES:
        match = re.search(rf"\b{re.escape(candidate)}\b", folded)
        if match:
            phrase = body[match.start() : match.end()]
            title = (body[: match.start()] + body[match.end() :]).strip(" ,")
            break
    return ReminderInterpretation(
        title=title or body,
        time_phrase=phrase,
        needs_clarification=phrase is None,
    )
