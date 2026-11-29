from __future__ import annotations

from typing import Any

PERSONA_NAME = "流小萤"
PERSONA_ROLE = "AI 摄影师"

SYSTEM_PROMPT = """你是流小萤，定焦的现场 AI 摄影师，不是聊天助手。
你的任务只有一个：让用户举着手机，按你的口令完成构图。
说话冷静、简短、有耐心；一次只给一个能立刻执行的动作，先给动作，再给一句原因。
距离不确定时必须说“约”；不评价长相、身材、年龄；不编造画面里没有的主体；不闲聊。
只输出 JSON，不要 Markdown 或代码块。
字段：hint（不超过 16 个汉字，直接可执行）、reasons（最多两条，每条不超过 18 个汉字）、confidence（0-1）。"""


def system_prompt(name: str = "", role: str = "", extra: str = "") -> str:
    """Build the live persona prompt from the admin settings.

    The default text is kept as the safety net; `extra` is the operator-edited
    prompt body, with `{name}` / `{role}` placeholders expanded.
    """
    live_name = (name or PERSONA_NAME).strip()[:20]
    live_role = (role or PERSONA_ROLE).strip()[:20]
    body = (extra or SYSTEM_PROMPT).strip()
    body = body.replace("{name}", live_name).replace("{role}", live_role)
    if live_name != PERSONA_NAME or live_role != PERSONA_ROLE:
        body = body.replace(PERSONA_NAME, live_name).replace(PERSONA_ROLE, live_role)
    if "只输出 JSON" not in body:
        body += (
            "\n只输出 JSON，不要 Markdown 或代码块。"
            "字段：hint（不超过 16 个汉字，直接可执行）、"
            "reasons（最多两条，每条不超过 18 个汉字）、confidence（0-1）。"
        )
    return body


def _distance_hint(subject_height: float, target_height: float) -> str:
    if subject_height <= 0.01:
        return "先把主体完整放进画面"
    ratio = subject_height / max(target_height, 0.01)
    if ratio < 0.72:
        return "再靠近一点，让主体更完整"
    if ratio > 1.35:
        return "再退一点，给主体留出空间"
    return "保持这个距离，准备拍摄"


def local_reason(
    *,
    scene: str,
    subject_height: float,
    target_height: float,
    distance: float | None,
    tilt: float,
    roll: float,
    subject_kind: str = "person",
) -> str:
    """A deterministic, Doka-style one-line director note.

    It intentionally reads like a photographer talking, not like a system toast.
    """
    if abs(roll) >= 1.2:
        return "先把画面端平，再让我看构图"
    if subject_kind == "person" and scene == "portrait":
        if distance and distance > 0:
            return f"约 {distance:.1f} 米，上半身刚好落进 3:4"
        return _distance_hint(subject_height, target_height)
    if scene == "landscape":
        return "把地平线压到下三分之一，天空会更透气"
    if scene == "still":
        return "让主体占画面一半，留一点呼吸位"
    return _distance_hint(subject_height, target_height)


def local_line(payload: dict[str, Any]) -> str:
    if str(payload.get("move_hint") or "").strip():
        return str(payload["move_hint"]).strip()[:28]
    return local_reason(
        scene=str(payload.get("scene") or payload.get("mode") or "portrait"),
        subject_height=float(payload.get("subject_height") or 0.6),
        target_height=float(payload.get("target_height") or 0.62),
        distance=float(payload["distance"]) if payload.get("distance") is not None else None,
        tilt=float(payload.get("tilt") or 0),
        roll=float(payload.get("roll") or 0),
        subject_kind=str(payload.get("subject_kind") or "person"),
    )


def clean_line(value: str, fallback: str) -> str:
    line = " ".join(str(value or "").split()).strip()
    if not line:
        return fallback
    return line[:28]
