def retrieve_memory(message: str, memories: list[str]) -> list[str]:
    """Small deterministic retrieval baseline; returns only supplied memory text."""
    words = {word.casefold().strip(".,!?;:") for word in message.split() if len(word) > 2}
    ranked = []
    for memory in memories:
        overlap = words.intersection(
            word.casefold().strip(".,!?;:") for word in memory.split() if len(word) > 2
        )
        if overlap:
            ranked.append((len(overlap), memory))
    return [memory for _, memory in sorted(ranked, key=lambda item: -item[0])[:5]]
