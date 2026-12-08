#!/usr/bin/env python3
"""Zero-dependency Python 3 stdlib bridge to KDE Akonadi via konsolekalendar.

Outputs structured JSON for consumption by the Merkuro Calendar Plasma 6 widget.
Degrades gracefully when konsolekalendar (akonadi-calendar-tools) is not installed.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import hashlib
import io
import json
import re
import shutil
import subprocess
import sys
from typing import Any

PALETTE = [
    "#3daee9",  # Breeze Blue
    "#27ae60",  # Emerald
    "#f67400",  # Plasma Orange
    "#9b59b6",  # Amethyst
    "#da4453",  # Breeze Red
    "#1abc9c",  # Teal
    "#fdbc4b",  # Amber
    "#2980b9",  # Deep Blue
]

MISSING_BINARY_REASON = (
    "konsolekalendar is not installed. Install akonadi-calendar-tools to enable "
    "per-calendar filtering and extended event metadata; events from Plasma's "
    "pimevents plugin will still be displayed."
)

HEADER_KEYWORDS = {"date", "start date", "startdate", "summary", "title", "uid"}


def color_for_calendar(calendar_id: str) -> str:
    """Return a deterministic Breeze-friendly hex color for a calendar ID."""
    if not calendar_id:
        return PALETTE[0]
    digest = hashlib.sha256(calendar_id.encode("utf-8")).digest()
    return PALETTE[digest[0] % len(PALETTE)]


def run_konsolekalendar(args: list[str], timeout: int = 15) -> tuple[int, str, str]:
    """Execute konsolekalendar with the given arguments and return (rc, stdout, stderr)."""
    binary = shutil.which("konsolekalendar")
    if not binary:
        return 127, "", MISSING_BINARY_REASON
    try:
        proc = subprocess.run(
            [binary, *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            check=False,
        )
        return proc.returncode, proc.stdout, proc.stderr
    except subprocess.TimeoutExpired:
        return 124, "", f"konsolekalendar timed out after {timeout}s"
    except OSError as exc:
        return 1, "", str(exc)


def parse_calendars_output(output: str) -> list[dict[str, str]]:
    """Parse stdout from `konsolekalendar --list-calendars` into calendar dicts."""
    calendars: list[dict[str, str]] = []
    seen_ids: set[str] = set()

    for raw_line in output.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        lower = line.lower()
        if set(line) <= {"-", "=", " ", "\t"}:
            continue
        if re.match(r"^(id|collection|calendar)\b[\s|:-]+(name|title|summary)\b", lower):
            continue

        cal_id = ""
        cal_name = ""

        # Pattern 1: "12 : Personal" or "12: Personal" or "12 - Personal"
        match = re.match(r"^([A-Za-z0-9_.-]+)\s*(?::|-|\|)\s*(.+)$", line)
        if match:
            cal_id, cal_name = match.group(1).strip(), match.group(2).strip()
        else:
            # Pattern 2: "12   Personal Calendar" (whitespace-separated columns)
            match_ws = re.match(r"^(\d+)\s{2,}(.+)$", line)
            if match_ws:
                cal_id, cal_name = match_ws.group(1).strip(), match_ws.group(2).strip()
            else:
                # Pattern 3: "Personal Calendar (ID: 12)"
                match_paren = re.match(r"^(.+?)\s*\((?:ID|id):\s*([^)]+)\)$", line)
                if match_paren:
                    cal_name, cal_id = match_paren.group(1).strip(), match_paren.group(2).strip()

        if not cal_id or not cal_name or cal_id in seen_ids:
            continue
        seen_ids.add(cal_id)
        calendars.append(
            {
                "id": cal_id,
                "name": cal_name,
                "color": color_for_calendar(cal_id),
            }
        )

    return calendars


def _parse_date(value: str) -> dt.date | None:
    text = value.strip()
    if not text:
        return None
    if "T" in text:
        text = text.split("T", 1)[0]
    for fmt in ("%Y-%m-%d", "%Y/%m/%d", "%d.%m.%Y", "%m/%d/%Y"):
        try:
            return dt.datetime.strptime(text, fmt).date()
        except ValueError:
            continue
    return None


def _parse_time(value: str) -> dt.time | None:
    text = value.strip()
    if not text or text in {"--:--", "-"}:
        return None
    if "T" in text:
        text = text.split("T", 1)[1]
    text = text.rstrip("Z")
    if "+" in text:
        text = text.split("+", 1)[0]
    for fmt in ("%H:%M:%S", "%H:%M"):
        try:
            return dt.datetime.strptime(text, fmt).time()
        except ValueError:
            continue
    return None


def _normalize_date_range(
    start_date_str: str,
    start_time_str: str,
    end_date_str: str,
    end_time_str: str,
) -> tuple[dt.date, dt.date, str, str, bool] | None:
    start_d = _parse_date(start_date_str)
    if start_d is None:
        return None
    end_d = _parse_date(end_date_str) or start_d
    if end_d < start_d:
        end_d = start_d

    start_t = _parse_time(start_time_str)
    end_t = _parse_time(end_time_str)

    is_all_day = False
    if start_t is None and end_t is None:
        is_all_day = True
    elif (
        start_t == dt.time(0, 0)
        and end_t in (None, dt.time(0, 0), dt.time(23, 59), dt.time(23, 59, 59))
        and (end_d > start_d or end_t != dt.time(0, 0))
    ):
        is_all_day = True
    elif start_t == dt.time(0, 0) and end_t == dt.time(0, 0) and end_d > start_d:
        is_all_day = True

    # For all-day events ending at 00:00 on the exclusive next day, treat last inclusive day as end_d - 1.
    inclusive_end_d = end_d
    if is_all_day and end_t == dt.time(0, 0) and end_d > start_d:
        inclusive_end_d = end_d - dt.timedelta(days=1)

    if is_all_day:
        start_iso = f"{start_d.isoformat()}T00:00:00"
        end_iso = f"{inclusive_end_d.isoformat()}T23:59:59"
    else:
        effective_start_t = start_t or dt.time(0, 0)
        effective_end_t = end_t or effective_start_t
        start_iso = dt.datetime.combine(start_d, effective_start_t).isoformat()
        end_iso = dt.datetime.combine(inclusive_end_d, effective_end_t).isoformat()

    return start_d, inclusive_end_d, start_iso, end_iso, is_all_day


def _expand_event(
    *,
    uid: str,
    title: str,
    start_d: dt.date,
    end_d: dt.date,
    start_iso: str,
    end_iso: str,
    is_all_day: bool,
    location: str,
    description: str,
    calendar_id: str,
    calendar_name: str,
    color: str,
    req_start: dt.date,
    req_end: dt.date,
) -> list[dict[str, Any]]:
    span_start = max(start_d, req_start)
    span_end = min(end_d, req_end)
    if span_end < span_start:
        return []

    records: list[dict[str, Any]] = []
    cur = span_start
    while cur <= span_end:
        records.append(
            {
                "uid": uid,
                "title": title or "(Untitled event)",
                "start": start_iso,
                "end": end_iso,
                "date": cur.isoformat(),
                "isAllDay": is_all_day,
                "location": location,
                "description": description,
                "calendarId": calendar_id,
                "calendarName": calendar_name,
                "color": color,
                "isRecurring": False,
            }
        )
        cur += dt.timedelta(days=1)
    return records


def parse_csv_events(
    output: str,
    req_start: dt.date,
    req_end: dt.date,
    calendar_id: str = "",
    calendar_name: str = "",
    color: str = "",
) -> list[dict[str, Any]]:
    """Parse `konsolekalendar --export-type csv` stdout into normalized events."""
    stripped = output.strip()
    if not stripped:
        return []

    reader = csv.reader(io.StringIO(stripped))
    rows = [row for row in reader if any(cell.strip() for cell in row)]
    if not rows:
        return []

    header_map: dict[str, int] | None = None
    first_lower = {cell.strip().lower() for cell in rows[0]}
    if first_lower & HEADER_KEYWORDS:
        header_map = {cell.strip().lower(): idx for idx, cell in enumerate(rows[0])}
        data_rows = rows[1:]
    else:
        data_rows = rows

    def get_col(row: list[str], candidates: list[str], fallback_idx: int) -> str:
        if header_map is not None:
            for key in candidates:
                if key in header_map and header_map[key] < len(row):
                    return row[header_map[key]].strip()
            return ""
        return row[fallback_idx].strip() if fallback_idx < len(row) else ""

    effective_color = color or color_for_calendar(calendar_id)
    events: list[dict[str, Any]] = []

    for row in data_rows:
        if len(row) < 5:
            continue
        start_d_str = get_col(row, ["date", "start date", "startdate"], 0)
        start_t_str = get_col(row, ["start time", "starttime", "time"], 1)
        end_d_str = get_col(row, ["end date", "enddate"], 2)
        end_t_str = get_col(row, ["end time", "endtime"], 3)
        title = get_col(row, ["summary", "title"], 4)
        description = get_col(row, ["description", "notes"], 5)
        location = get_col(row, ["location"], 6)
        uid = get_col(row, ["uid", "id"], 7)

        normalized = _normalize_date_range(start_d_str, start_t_str, end_d_str, end_t_str)
        if normalized is None:
            continue
        start_d, end_d, start_iso, end_iso, is_all_day = normalized

        events.extend(
            _expand_event(
                uid=uid,
                title=title,
                start_d=start_d,
                end_d=end_d,
                start_iso=start_iso,
                end_iso=end_iso,
                is_all_day=is_all_day,
                location=location,
                description=description,
                calendar_id=calendar_id,
                calendar_name=calendar_name,
                color=effective_color,
                req_start=req_start,
                req_end=req_end,
            )
        )

    return events


def parse_text_events(
    output: str,
    req_start: dt.date,
    req_end: dt.date,
    calendar_id: str = "",
    calendar_name: str = "",
    color: str = "",
) -> list[dict[str, Any]]:
    """Parse plain-text `konsolekalendar --view` output as a fallback."""
    effective_color = color or color_for_calendar(calendar_id)
    events: list[dict[str, Any]] = []

    current: dict[str, str] = {}
    last_key = ""

    def flush_current() -> None:
        if not current:
            return
        date_val = current.get("date", "")
        time_val = current.get("time", "")
        start_d_str = date_val
        end_d_str = current.get("end date", date_val)
        start_t_str = current.get("start time", "")
        end_t_str = current.get("end time", "")

        # Handle "Date: 2026-12-08 (Tuesday)" or "Date: 2026-12-08 - 2026-12-09"
        date_matches = re.findall(r"\d{4}-\d{2}-\d{2}", date_val)
        if date_matches:
            start_d_str = date_matches[0]
            if len(date_matches) > 1:
                end_d_str = date_matches[1]

        # Handle "Time: 09:00 - 10:30" or "Date: 2026-12-08 09:00 - 10:30"
        if not start_t_str:
            time_matches = re.findall(r"\b(\d{1,2}:\d{2}(?::\d{2})?)\b", f"{time_val} {date_val}")
            if len(time_matches) >= 1:
                start_t_str = time_matches[0]
            if len(time_matches) >= 2:
                end_t_str = time_matches[1]

        if "all day" in time_val.lower() or "all-day" in time_val.lower():
            start_t_str = ""
            end_t_str = ""

        normalized = _normalize_date_range(start_d_str, start_t_str, end_d_str, end_t_str)
        if normalized is None:
            return
        start_d, end_d, start_iso, end_iso, is_all_day = normalized
        events.extend(
            _expand_event(
                uid=current.get("uid", ""),
                title=current.get("summary", current.get("title", "")),
                start_d=start_d,
                end_d=end_d,
                start_iso=start_iso,
                end_iso=end_iso,
                is_all_day=is_all_day,
                location=current.get("location", ""),
                description=current.get("description", ""),
                calendar_id=calendar_id,
                calendar_name=calendar_name,
                color=effective_color,
                req_start=req_start,
                req_end=req_end,
            )
        )

    for raw_line in output.splitlines():
        line = raw_line.rstrip()
        if not line.strip() or set(line.strip()) <= {"-", "="}:
            flush_current()
            current = {}
            last_key = ""
            continue

        field_match = re.match(
            r"^(Date|End Date|Time|Start Time|End Time|Summary|Title|Location|Description|UID)\s*:\s*(.*)$",
            line.strip(),
            re.IGNORECASE,
        )
        if field_match:
            key = field_match.group(1).lower()
            val = field_match.group(2).strip()
            if key in current and key == "date":
                flush_current()
                current = {}
            current[key] = val
            last_key = key
        elif last_key and (line.startswith(" ") or line.startswith("\t")):
            current[last_key] = f"{current.get(last_key, '')} {line.strip()}".strip()

    flush_current()
    return events


def mark_recurring_events(events: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Mark events sharing the same non-empty UID across distinct dates as recurring."""
    dates_by_uid: dict[str, set[str]] = {}
    for ev in events:
        uid = ev.get("uid", "")
        if uid:
            dates_by_uid.setdefault(uid, set()).add(ev["date"])

    recurring_uids = {uid for uid, dates in dates_by_uid.items() if len(dates) > 1}
    for ev in events:
        if ev.get("uid", "") in recurring_uids:
            ev["isRecurring"] = True
    return events


def list_calendars() -> dict[str, Any]:
    """Query Akonadi calendars via konsolekalendar --list-calendars."""
    if not shutil.which("konsolekalendar"):
        return {
            "available": False,
            "calendars": [],
            "reason": MISSING_BINARY_REASON,
        }

    rc, stdout, stderr = run_konsolekalendar(["--list-calendars"])
    if rc != 0:
        return {
            "available": True,
            "calendars": [],
            "error": stderr.strip() or f"konsolekalendar exited with status {rc}",
        }

    return {
        "available": True,
        "calendars": parse_calendars_output(stdout),
    }


def _query_events_for_calendar(
    req_start: dt.date,
    req_end: dt.date,
    calendar_id: str = "",
    calendar_name: str = "",
    color: str = "",
) -> tuple[list[dict[str, Any]], str | None]:
    base_args = [
        "--view",
        "--all",
        "--start-date",
        req_start.isoformat(),
        "--end-date",
        req_end.isoformat(),
    ]
    if calendar_id:
        base_args.extend(["--calendar", calendar_id])

    rc, stdout, stderr = run_konsolekalendar([*base_args, "--export-type", "csv"])
    if rc == 0:
        events = parse_csv_events(
            stdout,
            req_start,
            req_end,
            calendar_id=calendar_id,
            calendar_name=calendar_name,
            color=color,
        )
        if events or not stdout.strip():
            return events, None
        # If konsolekalendar ignored --export-type csv and emitted text:
        text_events = parse_text_events(
            stdout,
            req_start,
            req_end,
            calendar_id=calendar_id,
            calendar_name=calendar_name,
            color=color,
        )
        return text_events, None

    # Fallback: retry without --export-type csv
    rc_txt, stdout_txt, stderr_txt = run_konsolekalendar(base_args)
    if rc_txt != 0:
        err = stderr_txt.strip() or stderr.strip() or f"konsolekalendar exited with status {rc_txt}"
        return [], err

    return (
        parse_text_events(
            stdout_txt,
            req_start,
            req_end,
            calendar_id=calendar_id,
            calendar_name=calendar_name,
            color=color,
        ),
        None,
    )


def fetch_events(
    start_str: str,
    end_str: str,
    calendar_filter: list[str] | None = None,
) -> dict[str, Any]:
    """Fetch Akonadi events for [start_str, end_str] optionally filtered by calendar IDs."""
    req_start = _parse_date(start_str)
    req_end = _parse_date(end_str)
    if req_start is None or req_end is None or req_end < req_start:
        return {
            "available": bool(shutil.which("konsolekalendar")),
            "calendars": [],
            "events": [],
            "error": f"Invalid date range: start={start_str!r}, end={end_str!r}",
        }

    if not shutil.which("konsolekalendar"):
        return {
            "available": False,
            "calendars": [],
            "events": [],
            "reason": MISSING_BINARY_REASON,
        }

    cal_info = list_calendars()
    calendars: list[dict[str, str]] = cal_info.get("calendars", [])
    errors: list[str] = []
    if cal_info.get("error"):
        errors.append(str(cal_info["error"]))

    all_events: list[dict[str, Any]] = []
    filter_set = {cid.strip() for cid in (calendar_filter or []) if cid.strip()}

    if calendars:
        selected = [c for c in calendars if not filter_set or c["id"] in filter_set]
        for cal in selected:
            cal_events, err = _query_events_for_calendar(
                req_start,
                req_end,
                calendar_id=cal["id"],
                calendar_name=cal["name"],
                color=cal["color"],
            )
            if err:
                errors.append(f"{cal['name']}: {err}")
            all_events.extend(cal_events)
    elif not filter_set:
        cal_events, err = _query_events_for_calendar(req_start, req_end)
        if err:
            errors.append(err)
        all_events.extend(cal_events)

    mark_recurring_events(all_events)
    all_events.sort(key=lambda e: (e["date"], not e["isAllDay"], e["start"], e["title"]))

    result: dict[str, Any] = {
        "available": True,
        "calendars": calendars,
        "events": all_events,
    }
    if errors:
        result["error"] = "; ".join(errors)
    return result


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Akonadi / Merkuro Calendar JSON bridge via konsolekalendar",
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument(
        "--list-calendars",
        action="store_true",
        help="List detected Akonadi calendars as JSON",
    )
    mode.add_argument(
        "--events",
        action="store_true",
        help="Fetch events within --start and --end as JSON",
    )
    parser.add_argument("--start", help="Range start date (YYYY-MM-DD)")
    parser.add_argument("--end", help="Range end date (YYYY-MM-DD)")
    parser.add_argument(
        "--calendars",
        default="",
        help="Comma-separated list of calendar IDs to include",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)

    if args.list_calendars:
        payload = list_calendars()
    else:
        if not args.start or not args.end:
            payload = {
                "available": bool(shutil.which("konsolekalendar")),
                "calendars": [],
                "events": [],
                "error": "--start and --end are required with --events",
            }
        else:
            cal_ids = [c for c in args.calendars.split(",") if c.strip()] if args.calendars else None
            payload = fetch_events(args.start, args.end, calendar_filter=cal_ids)

    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
