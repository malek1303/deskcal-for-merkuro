"""Regression tests for DayCell vertical budget and 3-event pill guarantee."""

from __future__ import annotations

import math
import unittest
from pathlib import Path

UI_DIR = Path(__file__).resolve().parent.parent / "package" / "contents" / "ui"


def compute_day_cell_layout(
    cell_height: int,
    event_count: int,
    max_visible_events: int = 3,
    font_metrics_height: float = 13.0,
) -> dict[str, int | bool]:
    """Mirror the exact vertical layout math from package/contents/ui/DayCell.qml."""
    top_row_height = 15
    pill_spacing = 1
    available_event_height = max(0, cell_height - 4 - top_row_height - 1)
    pill_height = min(16, max(12, math.floor((available_event_height - 2 * pill_spacing) / 3)))
    max_fitting_pills = (
        0
        if available_event_height <= 0
        else max(3, math.floor((available_event_height + pill_spacing) / (pill_height + pill_spacing)))
    )
    single_event_two_line_height = math.ceil(font_metrics_height * 2.1) + 4
    use_two_line_pills = event_count == 1 and available_event_height >= single_event_two_line_height
    visible_count = (
        min(event_count, max(3, max_visible_events), max_fitting_pills)
        if event_count > 0
        else 0
    )
    return {
        "availableEventHeight": available_event_height,
        "pillHeight": pill_height,
        "maxFittingPills": max_fitting_pills,
        "useTwoLinePills": use_two_line_pills,
        "visibleCount": visible_count,
        "stackedHeight": (visible_count * pill_height + max(0, visible_count - 1) * pill_spacing)
        if not use_two_line_pills
        else min(single_event_two_line_height, available_event_height),
    }


class TestDayCellLayoutMath(unittest.TestCase):
    def test_three_events_guaranteed_at_min_and_default_cell_heights(self) -> None:
        for cell_height in (58, 60, 68):
            res = compute_day_cell_layout(cell_height=cell_height, event_count=3, max_visible_events=3)
            self.assertEqual(res["visibleCount"], 3, f"Expected 3 visible pills at cellHeight={cell_height}")
            self.assertFalse(res["useTwoLinePills"])
            self.assertLessEqual(
                res["stackedHeight"],
                res["availableEventHeight"],
                f"Stacked pills overflowed at cellHeight={cell_height}",
            )

    def test_two_events_stay_single_line_and_show_both(self) -> None:
        res = compute_day_cell_layout(cell_height=60, event_count=2, max_visible_events=3)
        self.assertEqual(res["visibleCount"], 2)
        self.assertFalse(res["useTwoLinePills"])

    def test_single_event_allows_two_lines_when_space_available(self) -> None:
        res = compute_day_cell_layout(cell_height=60, event_count=1, max_visible_events=3)
        self.assertEqual(res["visibleCount"], 1)
        self.assertTrue(res["useTwoLinePills"])

    def test_qml_files_contain_required_vertical_constraints(self) -> None:
        day_cell_qml = (UI_DIR / "DayCell.qml").read_text(encoding="utf-8")
        full_repr_qml = (UI_DIR / "FullRepresentation.qml").read_text(encoding="utf-8")

        self.assertIn("readonly property int topRowHeight: 15", day_cell_qml)
        self.assertIn("Math.max(0, height - 4 - topRowHeight - 1)", day_cell_qml)
        self.assertIn("Math.min(eventCount, Math.max(3, maxVisibleEvents), maxFittingPills)", day_cell_qml)
        self.assertIn("Layout.minimumHeight: 380", full_repr_qml)
        self.assertIn("Math.round(580 * uiDensity)", full_repr_qml)
        self.assertIn("Math.round(430 * uiDensity)", full_repr_qml)

    def test_event_store_contains_startup_retry_and_ensure_akonadi(self) -> None:
        event_store_qml = (UI_DIR / "EventStore.qml").read_text(encoding="utf-8")
        self.assertIn("startupRetryTimer", event_store_qml)
        self.assertIn("akonadiPending", event_store_qml)
        self.assertIn("--ensure-akonadi", event_store_qml)
        self.assertIn("bridgeDebounceTimer", event_store_qml)


if __name__ == "__main__":
    unittest.main()
