from app.schemas import ActionRequest, ActionResponse


CONFIRMATION_REQUIRED = {
    "create_reminder",
    "create_calendar_event",
    "modify_event",
    "cancel_event",
    "delete_memory",
    "share_information",
    "make_call",
    "send_message",
    "save_personal_information",
}

SUPPORTED_INTENTS = CONFIRMATION_REQUIRED | {
    "ask_question",
    "search_memories",
    "search_photos",
    "search_contacts",
    "open_screen",
    "create_note",
    "suggest_activity",
    "prepare_message",
}


def plan_action(request: ActionRequest) -> ActionResponse:
    if request.intent not in SUPPORTED_INTENTS:
        return ActionResponse(
            status="prepared",
            intent=request.intent,
            message="I can’t carry out that action yet.",
        )
    if request.intent in CONFIRMATION_REQUIRED and not request.confirmed:
        return ActionResponse(
            status="confirmation_required",
            intent=request.intent,
            message="Please review the details and confirm before I continue.",
        )
    if request.intent in CONFIRMATION_REQUIRED:
        return ActionResponse(
            status="prepared",
            intent=request.intent,
            message="The action is confirmed and ready for its feature service.",
        )
    return ActionResponse(
        status="prepared",
        intent=request.intent,
        message="The request is ready for its feature service.",
    )
