"""Triage rule shared with the application: emotion -> complaint priority."""
HIGH_PRIORITY_EMOTIONS = {"angry", "fear", "sad"}


def priority_for(emotion: str | None) -> str:
    emotion = (emotion or "").lower()
    if emotion in HIGH_PRIORITY_EMOTIONS:
        return "high"
    if emotion == "neutral":
        return "medium"
    return "low"
