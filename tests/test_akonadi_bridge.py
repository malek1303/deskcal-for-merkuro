"""Unit tests for package/contents/scripts/akonadi_bridge.py."""

from __future__ import annotations

import datetime as dt
import io
import json
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent.parent / "package" / "contents" / "scripts"
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import akonadi_bridge  # noqa: E402


class TestAkonadiBridgeMissingBinary(unittest.TestCase):
    @mock.patch("akonadi_bridge.shutil.which", return_value=None)
    def test_list_calendars_missing_binary(self, _mock_which: mock.MagicMock) -> None:
        result = akonadi_bridge.list_calendars()
        self.assertFalse(result["available"])
        self.assertEqual(result["calendars"], [])
        self.assertIn("konsolekalendar", result["reason"])

    @mock.patch("akonadi_bridge.shutil.which", return_value=None)
    def test_fetch_events_missing_binary(self, _mock_which: mock.MagicMock) -> None:
        result = akonadi_bridge.fetch_events("2026-12-01", "2026-12-31")
        self.assertFalse(result["available"])
        self.assertEqual(result["calendars"], [])
        self.assertEqual(result["events"], [])
        self.assertIn("akonadi-calendar-tools", result["reason"])

    @mock.patch("akonadi_bridge.shutil.which", return_value=None)
    def test_cli_outputs_valid_json_when_missing(self, _mock_which: mock.MagicMock) -> None:
        buf = io.StringIO()
        with mock.patch("sys.stdout", buf):
            rc = akonadi_bridge.main(["--events", "--start", "2026-12-01", "--end", "2026-12-31"])
        self.assertEqual(rc, 0)
        parsed = json.loads(buf.getvalue())
        self.assertFalse(parsed["available"])
        self.assertEqual(parsed["events"], [])


class TestCalendarParsing(unittest.TestCase):
    def test_parse_multiple_calendar_formats(self) -> None:
        sample = "\n".join(
            [
                "ID  : Name",
                "-----------",
                "10  : Personal Calendar",
                "11 - Work & Projects",
                "12   Birthdays",
                "Family Events (ID: cal-family)",
            ]
        )
        calendars = akonadi_bridge.parse_calendars_output(sample)
        self.assertEqual(len(calendars), 4)
        self.assertEqual(calendars[0]["id"], "10")
        self.assertEqual(calendars[0]["name"], "Personal Calendar")
        self.assertEqual(calendars[1]["id"], "11")
        self.assertEqual(calendars[1]["name"], "Work & Projects")
        self.assertEqual(calendars[2]["id"], "12")
        self.assertEqual(calendars[2]["name"], "Birthdays")
        self.assertEqual(calendars[3]["id"], "cal-family")
        self.assertEqual(calendars[3]["name"], "Family Events")
        for cal in calendars:
            self.assertRegex(cal["color"], r"^#[0-9a-f]{6}$")


class TestCsvEventParsing(unittest.TestCase):
    def test_parse_csv_with_header_and_special_chars(self) -> None:
        csv_data = "\n".join(
            [
                "Date,Start Time,End Date,End Time,Summary,Description,Location,UID",
                '"2026-12-08","09:30","2026-12-08","10:15","Design, Review & Sync","Agenda: QML layout","Room 4B","uid-1"',
                '"2026-12-09","","2026-12-09","","Company Holiday","Office closed","","uid-2"',
            ]
        )
        events = akonadi_bridge.parse_csv_events(
            csv_data,
            dt.date(2026, 12, 1),
            dt.date(2026, 12, 31),
            calendar_id="10",
            calendar_name="Work",
            color="#3daee9",
        )
        self.assertEqual(len(events), 2)
        timed, allday = events[0], events[1]
        self.assertEqual(timed["title"], "Design, Review & Sync")
        self.assertEqual(timed["start"], "2026-12-08T09:30:00")
        self.assertEqual(timed["end"], "2026-12-08T10:15:00")
        self.assertFalse(timed["isAllDay"])
        self.assertEqual(timed["location"], "Room 4B")
        self.assertEqual(timed["calendarId"], "10")
        self.assertEqual(timed["calendarName"], "Work")

        self.assertTrue(allday["isAllDay"])
        self.assertEqual(allday["date"], "2026-12-09")

    def test_parse_headerless_csv_and_multiday_expansion(self) -> None:
        csv_data = '"2026-12-10","00:00","2026-12-13","00:00","KDE Akademy","","Online","uid-multi"'
        events = akonadi_bridge.parse_csv_events(
            csv_data,
            dt.date(2026, 12, 11),
            dt.date(2026, 12, 14),
            calendar_id="12",
            calendar_name="Conferences",
        )
        # Exclusive end 2026-12-13 00:00 -> inclusive days 10, 11, 12; clamped to [11, 14] -> 11, 12
        self.assertEqual([e["date"] for e in events], ["2026-12-11", "2026-12-12"])
        self.assertTrue(all(e["isAllDay"] for e in events))

    def test_recurring_uid_marked_across_dates(self) -> None:
        csv_data = "\n".join(
            [
                '"2026-12-01","09:00","2026-12-01","09:30","Standup","","","uid-rec"',
                '"2026-12-08","09:00","2026-12-08","09:30","Standup","","","uid-rec"',
                '"2026-12-08","14:00","2026-12-08","15:00","Dentist","","Clinic","uid-once"',
            ]
        )
        events = akonadi_bridge.parse_csv_events(
            csv_data,
            dt.date(2026, 12, 1),
            dt.date(2026, 12, 31),
        )
        akonadi_bridge.mark_recurring_events(events)
        rec = [e for e in events if e["uid"] == "uid-rec"]
        once = [e for e in events if e["uid"] == "uid-once"]
        self.assertTrue(all(e["isRecurring"] for e in rec))
        self.assertFalse(once[0]["isRecurring"])


class TestPlainTextFallbackParsing(unittest.TestCase):
    def test_parse_plain_text_blocks(self) -> None:
        txt = "\n".join(
            [
                "Date: 2026-12-15 (Tuesday)",
                "Time: 18:00 - 19:30",
                "Summary: Linux Meetup",
                "Location: Community Hub",
                "Description: Plasma 6 lightning talks",
                "  and QML demos",
                "UID: txt-1",
                "",
                "Date: 2026-12-16",
                "Time: All day",
                "Summary: Release Freeze",
                "UID: txt-2",
            ]
        )
        events = akonadi_bridge.parse_text_events(
            txt,
            dt.date(2026, 12, 1),
            dt.date(2026, 12, 31),
            calendar_id="5",
            calendar_name="Local",
        )
        self.assertEqual(len(events), 2)
        self.assertEqual(events[0]["title"], "Linux Meetup")
        self.assertEqual(events[0]["location"], "Community Hub")
        self.assertEqual(events[0]["description"], "Plasma 6 lightning talks and QML demos")
        self.assertEqual(events[0]["start"], "2026-12-15T18:00:00")
        self.assertEqual(events[0]["end"], "2026-12-15T19:30:00")
        self.assertTrue(events[1]["isAllDay"])


class TestFetchEventsIntegrationAndErrors(unittest.TestCase):
    @mock.patch("akonadi_bridge.shutil.which", return_value="/usr/bin/konsolekalendar")
    @mock.patch("akonadi_bridge.subprocess.run")
    def test_calendar_filtering_and_per_calendar_queries(
        self,
        mock_run: mock.MagicMock,
        _mock_which: mock.MagicMock,
    ) -> None:
        def side_effect(cmd: list[str], **_kwargs: object) -> subprocess.CompletedProcess[str]:
            if "--list-calendars" in cmd:
                return subprocess.CompletedProcess(
                    cmd,
                    0,
                    stdout="1: Personal\n2: Work\n",
                    stderr="",
                )
            if "--calendar" in cmd and "2" in cmd:
                return subprocess.CompletedProcess(
                    cmd,
                    0,
                    stdout='"2026-12-08","11:00","2026-12-08","12:00","Sprint Planning","","HQ","uid-w"\n',
                    stderr="",
                )
            return subprocess.CompletedProcess(cmd, 0, stdout="", stderr="")

        mock_run.side_effect = side_effect
        result = akonadi_bridge.fetch_events(
            "2026-12-01",
            "2026-12-31",
            calendar_filter=["2"],
        )
        self.assertTrue(result["available"])
        self.assertEqual(len(result["calendars"]), 2)
        self.assertEqual(len(result["events"]), 1)
        self.assertEqual(result["events"][0]["calendarId"], "2")
        self.assertEqual(result["events"][0]["calendarName"], "Work")

    @mock.patch("akonadi_bridge.shutil.which", return_value="/usr/bin/konsolekalendar")
    @mock.patch("akonadi_bridge.subprocess.run")
    def test_subprocess_timeout_and_error_handling(
        self,
        mock_run: mock.MagicMock,
        _mock_which: mock.MagicMock,
    ) -> None:
        mock_run.side_effect = subprocess.TimeoutExpired(cmd=["konsolekalendar"], timeout=15)
        result = akonadi_bridge.list_calendars()
        self.assertTrue(result["available"])
        self.assertEqual(result["calendars"], [])
        self.assertIn("timed out", result["error"])

    def test_invalid_date_range_returns_error_json(self) -> None:
        result = akonadi_bridge.fetch_events("2026-12-31", "2026-12-01")
        self.assertEqual(result["events"], [])
        self.assertIn("Invalid date range", result["error"])


if __name__ == "__main__":
    unittest.main()
