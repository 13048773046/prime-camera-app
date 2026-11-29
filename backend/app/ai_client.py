from __future__ import annotations

import base64
import json
import re
from typing import Any

import httpx

from .config import Settings
from .persona import SYSTEM_PROMPT, local_line, system_prompt
from .schemas import ComposeRequest


def _live_prompt() -> str:
    try:
        from . import store

        return system_prompt(
            store.get_setting("persona_name", ""),
            store.get_setting("persona_role", ""),
            store.get_setting("ai_prompt", ""),
        )
    except Exception:
        return SYSTEM_PROMPT


def _extract_json(text: str) -> dict[str, Any]:
    text = text.strip()
    text = re.sub(r"^```(?:json)?|```$", "", text, flags=re.MULTILINE).strip()
    start = text.find("{")
    end = text.rfind("}")
    if start < 0 or end <= start:
        raise ValueError("模型未返回 JSON")
    return json.loads(text[start : end + 1])


def _normalize_model_payload(payload: dict[str, Any], fallback: dict[str, Any]) -> dict[str, Any]:
    def box(key: str) -> list[float]:
        value = payload.get(key) or fallback[key]
        if isinstance(value, list) and len(value) == 4:
            return [round(float(x), 4) for x in value]
        return fallback[key]

    hint = str(payload.get("hint") or fallback["hint"]).strip()
    if len(hint) > 28:
        hint = hint[:28]
    reasons = payload.get("reasons") or fallback["reasons"]
    if not isinstance(reasons, list):
        reasons = [str(reasons)] if reasons else []
    reasons = [str(x)[:20] for x in reasons][:2]

    confidence = float(payload.get("confidence") or fallback["confidence"])
    confidence = min(max(confidence, 0.0), 1.0)

    return {
        "subject": str(payload.get("subject") or fallback["subject"]),
        "subject_box": box("subject_box"),
        "target_box": box("target_box"),
        "target_zoom": min(max(float(payload.get("target_zoom") or fallback["target_zoom"]), 0.5), 3.0),
        "horizon_fix": float(payload.get("horizon_fix") or fallback["horizon_fix"]),
        "hint": hint or fallback["hint"],
        "reasons": reasons,
        "confidence": confidence,
        "source": "model",
    }


async def _chat(settings: Settings, messages: list[dict[str, Any]], *, max_tokens: int | None = None) -> str | None:
    if not settings.ai_api_key:
        return None
    body: dict[str, Any] = {
        "model": settings.ai_model,
        "messages": messages,
        "max_tokens": max_tokens or settings.ai_max_tokens,
        "temperature": settings.ai_temperature,
        "response_format": {"type": "json_object"},
    }
    if settings.ai_reasoning_effort:
        body["reasoning_effort"] = settings.ai_reasoning_effort
    try:
        async with httpx.AsyncClient(timeout=settings.ai_timeout_seconds) as client:
            resp = await client.post(
                f"{settings.ai_api_base}/chat/completions",
                headers={
                    "Authorization": f"Bearer {settings.ai_api_key}",
                    "Content-Type": "application/json",
                },
                json=body,
            )
            resp.raise_for_status()
            data = resp.json()
        return (data.get("choices") or [{}])[0].get("message", {}).get("content", "") or None
    except Exception:
        return None


async def analyze_with_model(
    request: ComposeRequest, settings: Settings, fallback: dict[str, Any]
) -> dict[str, Any] | None:
    """Let DeepSeek phrase the director's note around a deterministic plan.

    DeepSeek's public API is a text model, so we never send `image_url` here.
    The geometry stays local; the model only turns it into 流小萤's voice and
    may adjust the confidence. This is the same split Doka uses between its
    scan plan and its client-side rendering, adapted to a text-only provider.
    """
    brief = {
        "scene": request.mode,
        "lens": request.device.lens,
        "zoom": request.device.zoom,
        "tilt": request.tilt,
        "roll": request.roll,
        "subject_box": fallback.get("subject_box"),
        "target_box": fallback.get("target_box"),
        "local_hint": fallback.get("hint"),
        "local_reasons": fallback.get("reasons"),
    }
    messages = [
        {"role": "system", "content": _live_prompt()},
        {
            "role": "user",
            "content": (
                "这是端侧视觉已经算好的构图方案，请不要改主体框和目标框，"
                "只把口令改写成流小萤会说的话，并给出最多两条理由。\n"
                + json.dumps(brief, ensure_ascii=False)
            ),
        },
    ]
    content = await _chat(settings, messages)
    if not content:
        return None
    try:
        payload = _extract_json(content)
    except Exception:
        return None
    return _normalize_model_payload(payload, fallback)


async def persona_line(payload: dict[str, Any], settings: Settings) -> tuple[str, str]:
    """Return (line, source). Falls back to the local director voice."""
    fallback = local_line(payload)
    content = await _chat(
        settings,
        [
            {"role": "system", "content": _live_prompt()},
            {
                "role": "user",
                "content": (
                    "用一句话给这次拍摄口令，16 个汉字以内，直接可执行。\n"
                    + json.dumps(payload, ensure_ascii=False)
                ),
            },
        ],
        max_tokens=2048,
    )
    if not content:
        return fallback, "local"
    try:
        parsed = _extract_json(content)
        line = str(parsed.get("hint") or parsed.get("line") or "").strip()
        if line:
            return line[:28], "model"
    except Exception:
        pass
    return fallback, "local"


_VISION_SYSTEM = """你是 PRIME 相机的视觉构图分析器。只输出 JSON，不要 Markdown。
字段：
- subject：主体是什么，中文 10 个字以内；
- subject_kind：person / object / group / animal / food / plant / scene 之一；
- scene：portrait / still / landscape / general 之一；
- subject_box：主体框 [x,y,w,h]，0-1 归一化，尽量紧贴主体；
- confidence：0-1；
- reason：一句中文构图观察。
不要编造画面里没有的主体。"""


def _vision_box(value: Any) -> list[float] | None:
    if not isinstance(value, list) or len(value) != 4:
        return None
    try:
        x, y, w, h = [float(v) for v in value]
    except Exception:
        return None
    if w <= 0.01 or h <= 0.01:
        return None
    x, y = max(0.0, min(x, 1.0)), max(0.0, min(y, 1.0))
    w, h = min(w, 1.0 - x), min(h, 1.0 - y)
    if w < 0.02 or h < 0.02:
        return None
    return [round(x, 4), round(y, 4), round(w, 4), round(h, 4)]


async def analyze_image_with_model(
    data: bytes,
    settings: Settings,
    *,
    mime: str = "image/jpeg",
    focus_box: list[float] | None = None,
) -> dict[str, Any] | None:
    """Ask DeepSeek Flash to recognize the frame.

    This is intentionally a separate model from `deepseek-v4-pro`: Pro has no
    image input. The endpoint is for deep/semantic scans, not every camera
    preview frame; on-device Vision keeps the per-frame tracking responsive.
    """
    if not settings.ai_api_key or not settings.ai_vision_model:
        return None
    encoded = base64.b64encode(data).decode()
    ask = "识别这张取景图，重点给出主体类别和主体框。"
    if focus_box:
        # 用户长按指定过主体：让模型只描述这个框里的人/物，
        # 否则多人画面它会按“最显眼”重新挑一个，和用户选的对不上。
        ask += (
            " 用户已指定主体在归一化框 "
            + json.dumps([round(float(v), 4) for v in focus_box])
            + " 内，请只描述这个框内的主体，subject_box 贴紧它，不要换成画面里其他人。"
        )
    messages = [
        {"role": "system", "content": _VISION_SYSTEM},
        {
            "role": "user",
            "content": [
                {"type": "text", "text": ask},
                {
                    "type": "image_url",
                    "image_url": {"url": f"data:{mime};base64,{encoded}"},
                },
            ],
        },
    ]
    body: dict[str, Any] = {
        "model": settings.ai_vision_model,
        "messages": messages,
        "max_tokens": 2048,
        "temperature": 0.1,
        "reasoning_effort": settings.ai_reasoning_effort or "high",
        "response_format": {"type": "json_object"},
    }
    try:
        async with httpx.AsyncClient(timeout=settings.ai_vision_timeout_seconds) as client:
            resp = await client.post(
                f"{settings.ai_api_base}/chat/completions",
                headers={
                    "Authorization": f"Bearer {settings.ai_api_key}",
                    "Content-Type": "application/json",
                },
                json=body,
            )
            resp.raise_for_status()
            payload = resp.json()
        content = (payload.get("choices") or [{}])[0].get("message", {}).get("content", "") or ""
        parsed = _extract_json(content)
    except Exception:
        return None
    box = _vision_box(parsed.get("subject_box"))
    if not box:
        return None
    kind = str(parsed.get("subject_kind") or "object").strip().lower()
    if kind not in {"person", "object", "group", "animal", "food", "plant", "scene"}:
        kind = "object"
    scene = str(parsed.get("scene") or "general").strip().lower()
    if scene not in {"portrait", "still", "landscape", "general"}:
        scene = "general"
    return {
        "subject": str(parsed.get("subject") or "").strip()[:20],
        "subject_kind": kind,
        "scene": scene,
        "subject_box": box,
        "confidence": min(max(float(parsed.get("confidence") or 0.0), 0.0), 1.0),
        "reason": str(parsed.get("reason") or "").strip()[:80],
        "source": "deepseek-vision",
        "model": settings.ai_vision_model,
    }
