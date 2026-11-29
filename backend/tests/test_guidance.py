from app.guidance import make_guidance


def _plan(box, target_cx=0.5, target_h=0.64):
    return {
        "subject_box": box,
        "subject_cx": box[0] + box[2] / 2,
        "target_cx": target_cx,
        "target_height": target_h,
        "estimated_distance": 1.75 * (target_h / max(box[3], 0.05)),
    }


def test_subject_left_guides_left():
    guide = make_guidance(
        plan=_plan([0.03, 0.2, 0.24, 0.62]),
        scene="portrait",
        subject_kind="person",
        brightness=0.6,
        aspect="3:4",
    )
    assert guide["MoveSide"] == "left"
    assert guide["MoveSteps"] >= 1
    assert "向左" in guide["MoveHint"]


def test_small_subject_moves_forward():
    guide = make_guidance(
        plan=_plan([0.38, 0.3, 0.24, 0.28]),
        scene="portrait",
        subject_kind="person",
        brightness=0.6,
        aspect="3:4",
    )
    assert guide["MoveDirection"] == "forward"
    assert guide["MoveMeters"] > 0
    assert "向前" in guide["MoveHint"]


def test_large_subject_moves_back():
    guide = make_guidance(
        plan=_plan([0.2, 0.02, 0.6, 0.92]),
        scene="portrait",
        subject_kind="person",
        brightness=0.6,
        aspect="3:4",
    )
    assert guide["MoveMeters"] < 0
    assert "后退" in guide["MoveHint"]


def test_landscape_recommends_wide_and_16_9():
    guide = make_guidance(
        plan=_plan([0.2, 0.2, 0.6, 0.4], target_h=0.62),
        scene="landscape",
        subject_kind="scene",
        brightness=0.7,
        aspect="3:4",
    )
    assert guide["RecommendedLens"] == "ultraWide"
    assert guide["RecommendedAspect"] == "16:9"
    assert guide["FilterId"]
    assert guide["PersonaName"] == "流小萤"


def test_persona_line_prefers_structured_move_hint():
    from app.persona import local_line

    line = local_line({"scene": "portrait", "move_hint": "向左半步，再向前约 1.2 米"})
    assert line == "向左半步，再向前约 1.2 米"
