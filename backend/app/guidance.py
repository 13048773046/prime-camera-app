from __future__ import annotations

from typing import Any

STEP_METERS = 0.65
_CN_NUM = {1: "一", 2: "两", 3: "三", 4: "四", 5: "五"}


def _side_label(direction: str, steps: int) -> str:
    count = _CN_NUM.get(steps, str(steps))
    if direction == "left":
        return "向左半步" if steps <= 1 else f"向左{count}步"
    if direction == "right":
        return "向右半步" if steps <= 1 else f"向右{count}步"
    return ""


def _distance_label(meters: float) -> str:
    if meters > 0:
        return f"向前约 {meters:.1f} 米"
    return f"后退约 {abs(meters):.1f} 米"


# Doka 的 AI 滤镜一次给三张卡：主推 + 同风格两张备选。
# id 必须和客户端 `lib/data/filters.dart` 里的滤镜 id 对齐。
_FILTER_ALTERNATES: dict[str, list[tuple[str, str, str]]] = {
    "low": [
        ("S400", "doka_s400", "暗光下再提一档，肤色不发灰"),
        ("Gold 200", "k_gold200", "暖黄一点，夜景更有人情味"),
    ],
    "portrait": [
        ("Portra 400", "k_portra400", "肤色更暖，室内光更柔"),
        ("400H", "f_400h", "轻微偏青，日系清淡"),
        ("S160", "doka_s160", "更贴近肉眼，妆面不被吃掉"),
    ],
    "landscape": [
        ("Velvia", "f_velvia", "天空和植被更饱和"),
        ("CC", "f_cc", "压住高光，云层更干净"),
        ("CN", "f_cn", "暖调，远处更有层次"),
    ],
    "still": [
        ("Classic Chrome", "f_classic_chrome", "低饱和，材质更冷静"),
        ("Portra 160", "k_portra160", "米白更柔，适合食物和布料"),
        ("AP 100", "agfa_ap100", "黑白，只看形状和光"),
    ],
    "default": [
        ("S100", "f_s100", "更淡一点，适合阴天"),
        ("Portra 400", "k_portra400", "暖肤色，通用"),
        ("CC", "f_cc", "低对比，街拍更耐看"),
    ],
}


def _filter_alternates(
    scene: str, brightness: float, primary_id: str
) -> list[dict[str, str]]:
    if brightness < 0.32:
        pool = _FILTER_ALTERNATES["low"]
    elif scene in _FILTER_ALTERNATES:
        pool = _FILTER_ALTERNATES[scene]
    else:
        pool = _FILTER_ALTERNATES["default"]
    return [
        {"name": name, "id": filter_id, "reason": reason}
        for name, filter_id, reason in pool
        if filter_id != primary_id
    ][:2]


def _choose_filter(scene: str, brightness: float) -> tuple[str, str, str]:
    if brightness < 0.32:
        return "C200", "f_c200", "光线偏暗，暖一点让肤色不发灰"
    if scene == "portrait":
        return "清透", "doka_s100", "让肤色更干净，保留环境光"
    if scene == "landscape":
        return "暖调", "f_cn", "压住天空高光，让远处更有层次"
    if scene == "still":
        return "原片", "none", "先保留真实颜色和材质"
    return "清透", "doka_s100", "轻微提亮，画面更通透"


def _choose_aspect(scene: str, subject_kind: str, box: list[float]) -> tuple[str, str]:
    width = box[2] if len(box) == 4 else 0.0
    if scene == "landscape":
        return "16:9", "横向场景更适合宽画幅"
    if subject_kind == "group" or width > 0.55:
        return "16:9", "多人/宽主体需要更多横向空间"
    if scene == "still":
        return "1:1", "静物用方画幅，主体更集中"
    return "3:4", "人像竖幅，主体比例更自然"


def _choose_lens(scene: str, box: list[float]) -> tuple[str, str]:
    width = box[2] if len(box) == 4 else 0.0
    if scene == "landscape":
        return "ultraWide", "广角能装下更多环境，透视也更开阔"
    if width > 0.62:
        return "ultraWide", "主体太宽，广角可把环境一起收进来"
    return "wide", "当前焦段已经够用，不需要换镜头"


def make_guidance(
    *,
    plan: dict[str, Any],
    scene: str,
    subject_kind: str,
    brightness: float,
    aspect: str,
) -> dict[str, Any]:
    """Turn the geometric plan into one actionable 流小萤 instruction.

    The backend never claims exact metres from a single RGB frame. It reports
    an estimate, a signed move distance and a step count; the client can decide
    how strongly to phrase it. The final capture decision stays on-device.
    """
    box = plan.get("subject_box") or [0.28, 0.18, 0.44, 0.62]
    subject_h = float(box[3])
    subject_cx = float(plan.get("subject_cx") or (box[0] + box[2] / 2))
    target_cx = float(plan.get("target_cx") or 0.5)
    target_h = float(plan.get("target_height") or 0.62)

    offset_x = round(subject_cx - target_cx, 3)
    if offset_x > 0.07:
        side = "right"
        steps = 1 if offset_x <= 0.18 else 2
    elif offset_x < -0.07:
        side = "left"
        steps = 1 if abs(offset_x) <= 0.18 else 2
    else:
        side = "hold"
        steps = 0

    # 1.75 m is the calibrated half-body distance used by the local planner.
    current_distance = float(
        plan.get("estimated_distance") or 1.75 * (target_h / max(subject_h, 0.05))
    )
    target_distance = round(min(8.0, max(0.5, 1.75 * (target_h / 0.64))), 2)
    move_meters = round(current_distance - target_distance, 2)
    if abs(move_meters) < 0.25:
        move_meters = 0.0
        distance_side = "hold"
    elif move_meters > 0:
        distance_side = "forward"
    else:
        distance_side = "back"

    side_text = _side_label(side, steps) if side != "hold" else ""
    distance_text = _distance_label(move_meters) if move_meters else ""
    if side_text and distance_text:
        move_hint = f"{side_text}，再{distance_text}"
    elif side_text:
        move_hint = side_text
    elif distance_text:
        move_hint = distance_text
    else:
        move_hint = "保持这个位置"

    # One primary direction keeps the HUD readable; the compound hint still
    # carries the second correction for the user.
    if side != "hold" and (abs(offset_x) >= 0.12 or not distance_text):
        primary = side
    elif distance_side != "hold":
        primary = distance_side
    else:
        primary = "hold"

    filter_name, filter_id, filter_reason = _choose_filter(scene, brightness)
    filter_alternates = _filter_alternates(scene, brightness, filter_id)
    recommended_aspect, aspect_reason = _choose_aspect(scene, subject_kind, box)
    recommended_lens, lens_reason = _choose_lens(scene, box)

    distance_text_full = (
        f"现在约 {current_distance:.1f} 米，目标约 {target_distance:.1f} 米"
        if move_meters
        else f"距离约 {current_distance:.1f} 米，保持住"
    )

    return {
        "MoveDirection": primary,
        "MoveSide": side,
        "MoveSteps": steps,
        "MoveMeters": move_meters,
        "CurrentDistanceMeters": round(current_distance, 2),
        "TargetDistanceMeters": target_distance,
        "DistanceLabel": distance_text_full,
        "MoveHint": move_hint,
        "FilterName": filter_name,
        "FilterId": filter_id,
        "FilterReason": filter_reason,
        "FilterAlternates": filter_alternates,
        "RecommendedAspect": recommended_aspect,
        "AspectReason": aspect_reason,
        "RecommendedLens": recommended_lens,
        "LensReason": lens_reason,
        "PersonaName": "流小萤",
        "PersonaLine": move_hint,
    }
