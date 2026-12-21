"""Unit tests for package/contents/scripts/akonadi_bridge.py."""

from __future__ import annotations

import datetime as dt
import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent.parent / "package" / "contents" / "scripts"
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import akonadi_bridge  # noqa: E402


class TestAkonadiBridgeMissingBackends(unittest.TestCase):
    @mock.patch("akonadi_bridge.read_akonadi_db_config", return_value=None)
    @mock.patch("akonadi_bridge.discover_local_ics_files", return_value=[])
    @mock.patch("akonadi_bridge.list_calendars_from_akonadi_db", return_value=(False, [], ""))
    @mock.patch("akonadi_bridge.shutil.which", return_value=None)
    def test_list_calendars_missing_all_backends(
        self,
        _mock_which: mock.MagicMock,
        _mock_db: mock.MagicMock,
        _mock_ics: mock.MagicMock,
        _mock_cfg: mock.MagicMock,
    ) -> None:
        result = akonadi_bridge.list_calendars()
        self.assertFalse(result["available"])
        self.assertFalse(result["akonadiPending"])
        self.assertEqual(result["backend"], "none")
        self.assertEqual(result["calendars"], [])
        self.assertIn("Akonadi", result["reason"])

    @mock.patch("akonadi_bridge.read_akonadi_db_config", return_value=None)
    @mock.patch("akonadi_bridge.discover_local_ics_files", return_value=[])
    @mock.patch("akonadi_bridge.fetch_events_from_akonadi_db", return_value=None)
    @mock.patch("akonadi_bridge.shutil.which", return_value=None)
    def test_fetch_events_missing_all_backends(
        self,
        _mock_which: mock.MagicMock,
        _mock_db: mock.MagicMock,
        _mock_ics: mock.MagicMock,
        _mock_cfg: mock.MagicMock,
    ) -> None:
        result = akonadi_bridge.fetch_events("2026-12-01", "2026-12-31")
        self.assertFalse(result["available"])
        self.assertFalse(result["akonadiPending"])
        self.assertEqual(result["calendars"], [])
        self.assertEqual(result["events"], [])
        self.assertIn("akonadi-calendar-tools", result["reason"])

    @mock.patch("akonadi_bridge.read_akonadi_db_config", return_value=None)
    @mock.patch("akonadi_bridge.discover_local_ics_files", return_value=[])
    @mock.patch("akonadi_bridge.fetch_events_from_akonadi_db", return_value=None)
    @mock.patch("akonadi_bridge.shutil.which", return_value=None)
    def test_cli_outputs_valid_json_when_missing(
        self,
        _mock_which: mock.MagicMock,
        _mock_db: mock.MagicMock,
        _mock_ics: mock.MagicMock,
        _mock_cfg: mock.MagicMock,
    ) -> None:
        buf = io.StringIO()
        with mock.patch("sys.stdout", buf):
            rc = akonadi_bridge.main(["--events", "--start", "2026-12-01", " --end".strip(), "2026-12-31"])
        self.assertEqual(rc, 0)
        parsed = json.loads(buf.getvalue())
        self.assertFalse(parsed["available"])
        self.assertFalse(parsed["akonadiPending"])
        self.assertEqual(parsed["events"], [])


class TestAkonadiDbParsing(unittest.TestCase):
    def test_parse_entity_display_and_color(self) -> None:
        self.assertEqual(
            akonadi_bridge.parse_entity_display('("Personal Calendar" "office-calendar" "" ())', "fallback"),
            "Personal Calendar",
        )
        self.assertEqual(
            akonadi_bridge.parse_entity_display('("" "view-calendar-birthday" "" ())', "Birthdays & Anniversaries"),
            "Birthdays & Anniversaries",
        )
        self.assertEqual(akonadi_bridge.normalize_hex_color("#ff1967d2", "27"), "#1967d2")
        self.assertEqual(akonadi_bridge.normalize_hex_color("#ABCDEF", "27"), "#abcdef")

    def test_direct_akonadi_db_query_and_filtering(self) -> None:
        ics_event = "\n".join(
            [
                "BEGIN:VCALENDAR",
                "VERSION:2.0",
                "BEGIN:VEVENT",
                "UID:ev-db-1",
                "SUMMARY:🏟⚽ Real Madrid vs Osasuna",
                "LOCATION:Santiago Bernabéu",
                "DESCRIPTION:La Liga",
                "DTSTART:20261213T180000",
                "DTEND:20261213T200000",
                "END:VEVENT",
                "END:VCALENDAR",
            ]
        )
        cal_row_hex = '("Real Madrid Calendar" "view-calendar" "" ())'.encode("utf-8").hex()
        cal_list_stdout = f"28\tuser@example.com\t\t#ff9a9cff\n29\treal\t{cal_row_hex}\t#ffcabdbf\n"
        events_stdout = f"29\t0\t{ics_event.encode('utf-8').hex()}\n"

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            sock_file = tmp_path / "mysql.socket"
            sock_file.touch()
            cfg_file = tmp_path / "akonadiserverrc"
            cfg_file.write_text(
                f"[%General]\nDriver=QMYSQL\n\n[QMYSQL]\nName=akonadi\nOptions=\"UNIX_SOCKET={sock_file}\"\n",
                encoding="utf-8",
            )

            def fake_mysql(_cfg: dict[str, str], sql: str, timeout: int = 10) -> tuple[bool, str, str]:
                if "FROM collectiontable" in sql:
                    return True, cal_list_stdout, ""
                self.assertIn("p.collectionId IN (29)", sql)
                return True, events_stdout, ""

            with mock.patch("akonadi_bridge._run_mysql_query", side_effect=fake_mysql):
                result = akonadi_bridge.fetch_events_from_akonadi_db(
                    dt.date(2026, 12, 1),
                    dt.date(2026, 12, 31),
                    calendar_filter=["29"],
                    config_path=cfg_file,
                )

        assert result is not None
        self.assertTrue(result["available"])
        self.assertFalse(result["akonadiPending"])
        self.assertEqual(result["backend"], "akonadi-db")
        self.assertEqual(len(result["calendars"]), 2)
        self.assertEqual(result["calendars"][1]["name"], "Real Madrid Calendar")
        self.assertEqual(result["calendars"][1]["color"], "#cabdbf")
        self.assertEqual(len(result["events"]), 1)
        self.assertEqual(result["events"][0]["title"], "🏟⚽ Real Madrid vs Osasuna")
        self.assertEqual(result["events"][0]["location"], "Santiago Bernabéu")
        self.assertEqual(result["events"][0]["calendarName"], "Real Madrid Calendar")


class TestIcsAndRruleParsing(unittest.TestCase):
    def test_ics_skips_valarm_vtimezone_and_handles_folding_and_tz(self) -> None:
        ics = "\r\n".join(
            [
                "BEGIN:VCALENDAR",
                "VERSION:2.0",
                "BEGIN:VTIMEZONE",
                "TZID:Africa/Cairo",
                "BEGIN:STANDARD",
                "DTSTART:19701001T030000",
                "RRULE:FREQ=YEARLY;BYMONTH=1",
                "END:STANDARD",
                "END:VTIMEZONE",
                "BEGIN:VEVENT",
                "UID:ev-fold",
                "SUMMARY:Folded\\, Title",
                "DESCRIPTION:Line 1\\nLine",
                " 2 continued",
                "LOCATION:Room 101",
                "DTSTART;TZID=Africa/Cairo:20261208T120000",
                "DURATION:PT1H30M",
                "BEGIN:VALARM",
                "ACTION:DISPLAY",
                "DESCRIPTION:Alarm text should not overwrite event description",
                "TRIGGER:-PT15M",
                "END:VALARM",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:ev-cancelled",
                "STATUS:CANCELLED",
                "SUMMARY:Cancelled Event",
                "DTSTART:20261208T150000",
                "DTEND:20261208T160000",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:ev-allday",
                "SUMMARY:Conference",
                "DTSTART;VALUE=DATE:20261210",
                "DTEND;VALUE=DATE:20261212",
                "END:VEVENT",
                "END:VCALENDAR",
            ]
        )
        events = akonadi_bridge.parse_ics_events(
            ics,
            dt.date(2026, 12, 1),
            dt.date(2026, 12, 31),
            calendar_id="28",
            calendar_name="Main",
            color="#9a9cff",
        )
        # 1 timed folded event + 2 days (Dec 10, Dec 11) for exclusive DTEND 20261212; cancelled skipped
        self.assertEqual(len(events), 3)
        self.assertEqual(events[0]["title"], "Folded, Title")
        self.assertEqual(events[0]["description"], "Line 1\nLine2 continued")
        self.assertEqual(events[0]["location"], "Room 101")
        self.assertFalse(events[0]["isAllDay"])
        self.assertFalse(events[0]["isRecurring"])
        self.assertEqual([events[1]["date"], events[2]["date"]], ["2026-12-10", "2026-12-11"])
        self.assertTrue(events[1]["isAllDay"])

    def test_rrule_yearly_weekly_monthly_and_exdate(self) -> None:
        ics = "\n".join(
            [
                "BEGIN:VCALENDAR",
                "BEGIN:VEVENT",
                "UID:bday-1",
                "SUMMARY:Annual Birthday",
                "DTSTART;VALUE=DATE:19961220",
                "DTEND;VALUE=DATE:19961221",
                "RRULE:FREQ=YEARLY",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:weekly-1",
                "SUMMARY:Team Sync",
                "DTSTART:20261201T100000",
                "DTEND:20261201T103000",
                "RRULE:FREQ=WEEKLY;BYDAY=TU,TH;UNTIL=20261215T235959",
                "EXDATE:20261208T100000",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:monthly-1",
                "SUMMARY:Last Thursday Review",
                "DTSTART:20261001T140000",
                "DTEND:20261001T150000",
                "RRULE:FREQ=MONTHLY;BYDAY=-1TH",
                "END:VEVENT",
                "END:VCALENDAR",
            ]
        )
        events = akonadi_bridge.parse_ics_events(
            ics,
            dt.date(2026, 12, 1),
            dt.date(2026, 12, 31),
        )
        by_uid: dict[str, list[str]] = {}
        for ev in events:
            by_uid.setdefault(ev["uid"], []).append(ev["date"])

        self.assertEqual(by_uid["bday-1"], ["2026-12-20"])
        # Dec 1 (Tue), Dec 3 (Thu), [Dec 8 excluded], Dec 10 (Thu), Dec 15 (Tue)
        self.assertEqual(by_uid["weekly-1"], ["2026-12-01", "2026-12-03", "2026-12-10", "2026-12-15"])
        # Last Thursday of Dec 2026 is Dec 31
        self.assertEqual(by_uid["monthly-1"], ["2026-12-31"])
        self.assertTrue(all(ev["isRecurring"] for ev in events))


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
    @mock.patch("akonadi_bridge.fetch_events_from_akonadi_db", return_value=None)
    @mock.patch("akonadi_bridge.shutil.which", return_value="/usr/bin/konsolekalendar")
    @mock.patch("akonadi_bridge.subprocess.run")
    def test_calendar_filtering_and_per_calendar_queries_konsolekalendar(
        self,
        mock_run: mock.MagicMock,
        _mock_which: mock.MagicMock,
        _mock_db: mock.MagicMock,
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
        self.assertEqual(result["backend"], "konsolekalendar")
        self.assertEqual(len(result["calendars"]), 2)
        self.assertEqual(len(result["events"]), 1)
        self.assertEqual(result["events"][0]["calendarId"], "2")
        self.assertEqual(result["events"][0]["calendarName"], "Work")

    @mock.patch("akonadi_bridge.fetch_events_from_akonadi_db", return_value=None)
    @mock.patch("akonadi_bridge.shutil.which", return_value=None)
    def test_local_ics_fallback_when_db_and_konsolekalendar_unavailable(
        self,
        _mock_which: mock.MagicMock,
        _mock_db: mock.MagicMock,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ics_path = Path(tmp) / "std.ics"
            ics_path.write_text(
                "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:ics-1\nSUMMARY:Local Task\nDTSTART:20261208T160000\nDTEND:20261208T170000\nEND:VEVENT\nEND:VCALENDAR\n",
                encoding="utf-8",
            )
            fake_cals = [{"id": "ics-std", "name": "Personal Calendar", "color": "#3daee9", "path": str(ics_path)}]
            with mock.patch("akonadi_bridge.discover_local_ics_files", return_value=fake_cals):
                result = akonadi_bridge.fetch_events("2026-12-01", "2026-12-31")

        self.assertTrue(result["available"])
        self.assertEqual(result["backend"], "ics-fallback")
        self.assertEqual(len(result["events"]), 1)
        self.assertEqual(result["events"][0]["title"], "Local Task")

    @mock.patch("akonadi_bridge.list_calendars_from_akonadi_db", return_value=(False, [], ""))
    @mock.patch("akonadi_bridge.shutil.which", return_value="/usr/bin/konsolekalendar")
    @mock.patch("akonadi_bridge.subprocess.run")
    def test_subprocess_timeout_and_error_handling(
        self,
        mock_run: mock.MagicMock,
        _mock_which: mock.MagicMock,
        _mock_db: mock.MagicMock,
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


class TestColdBootAkonadiPending(unittest.TestCase):
    def test_ics_fallback_marks_akonadi_pending_when_configured(self) -> None:
        fake_cfg = {"driver": "QMYSQL", "database": "akonadi", "socket": "/nonexistent/mysql.socket"}
        with tempfile.TemporaryDirectory() as tmp:
            ics_path = Path(tmp) / "std.ics"
            ics_path.write_text("BEGIN:VCALENDAR\nVERSION:2.0\nEND:VCALENDAR\n", encoding="utf-8")
            fake_cals = [{"id": "ics-std", "name": "Personal Calendar", "color": "#3daee9", "path": str(ics_path)}]
            with (
                mock.patch("akonadi_bridge.read_akonadi_db_config", return_value=fake_cfg),
                mock.patch("akonadi_bridge.fetch_events_from_akonadi_db", return_value=None),
                mock.patch("akonadi_bridge.discover_local_ics_files", return_value=fake_cals),
                mock.patch("akonadi_bridge.shutil.which", return_value=None),
            ):
                result = akonadi_bridge.fetch_events("2026-12-01", "2026-12-31")

        self.assertTrue(result["available"])
        self.assertEqual(result["backend"], "ics-fallback")
        self.assertTrue(result["akonadiPending"])
        self.assertEqual(result["events"], [])

    def test_ensure_akonadi_flag_starts_akonadictl_when_db_not_ready(self) -> None:
        fake_cfg = {"driver": "QMYSQL", "database": "akonadi", "socket": "/nonexistent/mysql.socket"}

        def fake_which(name: str) -> str | None:
            return "/usr/bin/akonadictl" if name == "akonadictl" else None

        with (
            mock.patch("akonadi_bridge.read_akonadi_db_config", return_value=fake_cfg),
            mock.patch("akonadi_bridge.fetch_events_from_akonadi_db", return_value=None),
            mock.patch("akonadi_bridge.discover_local_ics_files", return_value=[]),
            mock.patch("akonadi_bridge.shutil.which", side_effect=fake_which),
            mock.patch("akonadi_bridge.subprocess.Popen") as mock_popen,
        ):
            buf = io.StringIO()
            with mock.patch("sys.stdout", buf):
                rc = akonadi_bridge.main(
                    ["--events", "--start", "2026-12-01", "--end", "2026-12-31", "--ensure-akonadi"]
                )

        self.assertEqual(rc, 0)
        parsed = json.loads(buf.getvalue())
        self.assertTrue(parsed["akonadiPending"])
        mock_popen.assert_called_once()
        self.assertEqual(mock_popen.call_args.args[0], ["/usr/bin/akonadictl", "start"])


if __name__ == "__main__":
    unittest.main()
