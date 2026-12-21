#!/usr/bin/env python3
"""Zero-dependency Python 3 stdlib bridge to KDE Akonadi / Merkuro Calendar.

Backend priority:
  1. Direct Akonadi database query (MariaDB/MySQL via QMYSQL or SQLite via QSQLITE)
  2. konsolekalendar CLI (from akonadi-calendar-tools)
  3. Local KOrganizer / Akonadi iCalendar (.ics) resource files

Outputs structured JSON for consumption by the Merkuro Calendar Plasma 6 widget.
"""

from __future__ import annotations

import argparse
import calendar as pycal
import configparser
import csv
import datetime as dt
import glob
import hashlib
import io
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
from pathlib import Path
from typing import Any
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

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

EVENT_MIMETYPE = "application/x-vnd.akonadi.calendar.event"
MISSING_BACKEND_REASON = (
    "Could not connect to Akonadi database, konsolekalendar, or local .ics files. "
    "Ensure Akonadi is running (akonadictl start) or install akonadi-calendar-tools."
)

HEADER_KEYWORDS = {"date", "start date", "startdate", "summary", "title", "uid"}

WEEKDAY_MAP = {
    "MO": 0,
    "TU": 1,
    "WE": 2,
    "TH": 3,
    "FR": 4,
    "SA": 5,
    "SU": 6,
}


def color_for_calendar(calendar_id: str) -> str:
    """Return a deterministic Breeze-friendly hex color for a calendar ID."""
    if not calendar_id:
        return PALETTE[0]
    digest = hashlib.sha256(calendar_id.encode("utf-8")).digest()
    return PALETTE[digest[0] % len(PALETTE)]


def normalize_hex_color(raw_color: str, calendar_id: str = "") -> str:
    """Normalize Akonadi #AARRGGBB or #RRGGBB colors to #rrggbb."""
    text = (raw_color or "").strip().lower()
    if re.fullmatch(r"#[0-9a-f]{8}", text):
        return "#" + text[3:]
    if re.fullmatch(r"#[0-9a-f]{6}", text):
        return text
    return color_for_calendar(calendar_id)


def parse_entity_display(attr_value: str, fallback_name: str) -> str:
    """Parse Akonadi ENTITYDISPLAY attribute e.g. ('Name' 'icon' '' ())."""
    text = (attr_value or "").strip()
    if text.startswith("("):
        match = re.match(r'^\(\s*"((?:\\.|[^"\\])*)"', text)
        if match:
            display_name = (
                match.group(1).replace('\\"', '"').replace("\\\\", "\\").strip()
            )
            if display_name:
                return display_name
    return fallback_name


def _local_tz() -> dt.tzinfo:
    return dt.datetime.now().astimezone().tzinfo or dt.timezone.utc


def _xdg_config_home() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")


def _xdg_data_home() -> Path:
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")


# ---------------------------------------------------------------------------
# Tier 1: Direct Akonadi Database Backend (QMYSQL / QSQLITE)
# ---------------------------------------------------------------------------

def read_akonadi_db_config(config_path: Path | None = None) -> dict[str, str] | None:
    """Read Akonadi DB settings from ~/.config/akonadi/akonadiserverrc."""
    cfg_path = config_path or (_xdg_config_home() / "akonadi" / "akonadiserverrc")
    if not cfg_path.is_file():
        return None

    parser = configparser.ConfigParser(interpolation=None)
    try:
        parser.read(cfg_path, encoding="utf-8")
    except (configparser.Error, OSError):
        return None

    driver = parser.get("%General", "Driver", fallback="").strip()
    if not driver:
        return None

    if driver == "QMYSQL" and parser.has_section("QMYSQL"):
        sec = parser["QMYSQL"]
        options = sec.get("Options", "")
        socket_path = ""
        m = re.search(r"UNIX_SOCKET=([^;\s\"']+)", options)
        if m:
            socket_path = m.group(1).strip()

        if not socket_path:
            runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
            candidates = []
            if runtime_dir:
                candidates.append(Path(runtime_dir) / "akonadi" / "mysql.socket")
            candidates.extend(
                Path(p)
                for p in glob.glob(str(_xdg_data_home() / "akonadi" / "socket-*" / "mysql.socket"))
            )
            for cand in candidates:
                if cand.exists():
                    socket_path = str(cand)
                    break

        return {
            "driver": "QMYSQL",
            "database": sec.get("Name", "akonadi").strip() or "akonadi",
            "host": sec.get("Host", "").strip(),
            "user": sec.get("User", "").strip(),
            "password": sec.get("Password", "").strip(),
            "port": sec.get("Port", "").strip(),
            "socket": socket_path,
        }

    if driver == "QSQLITE" and parser.has_section("QSQLITE"):
        db_file = parser["QSQLITE"].get("Name", "").strip()
        if db_file and Path(db_file).is_file():
            return {
                "driver": "QSQLITE",
                "database": db_file,
            }

    return None


def _run_mysql_query(db_cfg: dict[str, str], sql: str, timeout: int = 10) -> tuple[bool, str, str]:
    client = shutil.which("mariadb") or shutil.which("mysql")
    if not client:
        return False, "", "mariadb/mysql CLI client not found"

    cmd = [client, "--batch", "--raw", "--skip-column-names", "--default-character-set=utf8mb4"]
    if db_cfg.get("socket"):
        cmd.append(f"--socket={db_cfg['socket']}")
    elif db_cfg.get("host"):
        cmd.append(f"--host={db_cfg['host']}")
        if db_cfg.get("port"):
            cmd.append(f"--port={db_cfg['port']}")
    if db_cfg.get("user"):
        cmd.append(f"--user={db_cfg['user']}")
    if db_cfg.get("password"):
        cmd.append(f"--password={db_cfg['password']}")
    cmd.extend([db_cfg.get("database", "akonadi"), "-e", sql])

    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            check=False,
        )
        if proc.returncode != 0:
            return False, "", proc.stderr.strip() or f"DB client exited with {proc.returncode}"
        return True, proc.stdout, ""
    except subprocess.TimeoutExpired:
        return False, "", f"Akonadi DB query timed out after {timeout}s"
    except OSError as exc:
        return False, "", str(exc)


def list_calendars_from_akonadi_db(config_path: Path | None = None) -> tuple[bool, list[dict[str, str]], str]:
    """Return (available, calendars, error_msg) from Akonadi's DB."""
    db_cfg = read_akonadi_db_config(config_path)
    if not db_cfg:
        return False, [], ""

    if db_cfg["driver"] == "QMYSQL":
        if db_cfg.get("socket") and not Path(db_cfg["socket"]).exists():
            return False, [], "Akonadi MySQL socket does not exist (server stopped?)"
        sql = (
            "SELECT c.id, c.name, "
            "COALESCE((SELECT HEX(ca.value) FROM collectionattributetable ca "
            "WHERE ca.collectionId = c.id AND ca.type = 'ENTITYDISPLAY' LIMIT 1), ''), "
            "COALESCE((SELECT CAST(ca.value AS CHAR) FROM collectionattributetable ca "
            "WHERE ca.collectionId = c.id AND ca.type = 'collectioncolor' LIMIT 1), '') "
            "FROM collectiontable c "
            "JOIN collectionmimetyperelation cmr ON cmr.Collection_id = c.id "
            "JOIN mimetypetable mt ON mt.id = cmr.MimeType_id "
            f"WHERE mt.name = '{EVENT_MIMETYPE}' AND c.enabled = 1 "
            "GROUP BY c.id ORDER BY c.id;"
        )
        ok, stdout, err = _run_mysql_query(db_cfg, sql)
        if not ok:
            return False, [], err

        calendars: list[dict[str, str]] = []
        for line in stdout.splitlines():
            if not line.strip():
                continue
            parts = line.split("\t")
            if len(parts) < 2:
                continue
            cal_id = parts[0].strip()
            raw_name = parts[1].strip()
            display_hex = parts[2].strip() if len(parts) > 2 else ""
            raw_color = parts[3].strip() if len(parts) > 3 else ""

            display_attr = ""
            if display_hex:
                try:
                    display_attr = bytes.fromhex(display_hex).decode("utf-8", errors="replace")
                except ValueError:
                    display_attr = ""
            cal_name = parse_entity_display(display_attr, raw_name)
            calendars.append(
                {
                    "id": cal_id,
                    "name": cal_name,
                    "color": normalize_hex_color(raw_color, cal_id),
                }
            )
        return True, calendars, ""

    if db_cfg["driver"] == "QSQLITE":
        try:
            conn = sqlite3.connect(f"file:{db_cfg['database']}?mode=ro", uri=True, timeout=5.0)
            try:
                cur = conn.cursor()
                cur.execute(
                    """
                    SELECT c.id, c.name,
                      COALESCE((SELECT ca.value FROM collectionattributetable ca
                                WHERE ca.collectionId = c.id AND ca.type = 'ENTITYDISPLAY' LIMIT 1), ''),
                      COALESCE((SELECT ca.value FROM collectionattributetable ca
                                WHERE ca.collectionId = c.id AND ca.type = 'collectioncolor' LIMIT 1), '')
                    FROM collectiontable c
                    JOIN collectionmimetyperelation cmr ON cmr.Collection_id = c.id
                    JOIN mimetypetable mt ON mt.id = cmr.MimeType_id
                    WHERE mt.name = ? AND c.enabled = 1
                    GROUP BY c.id ORDER BY c.id
                    """,
                    (EVENT_MIMETYPE,),
                )
                calendars = []
                for row in cur.fetchall():
                    cal_id = str(row[0])
                    raw_name = str(row[1] or "")
                    disp_raw = row[2].decode("utf-8", errors="replace") if isinstance(row[2], bytes) else str(row[2] or "")
                    col_raw = row[3].decode("utf-8", errors="replace") if isinstance(row[3], bytes) else str(row[3] or "")
                    calendars.append(
                        {
                            "id": cal_id,
                            "name": parse_entity_display(disp_raw, raw_name),
                            "color": normalize_hex_color(col_raw, cal_id),
                        }
                    )
                return True, calendars, ""
            finally:
                conn.close()
        except sqlite3.Error as exc:
            return False, [], str(exc)

    return False, [], ""


def _read_external_akonadi_part(data_ref: str) -> str:
    ref = data_ref.strip().rstrip("\x00")
    if not ref:
        return ""
    file_db_dir = _xdg_data_home() / "akonadi" / "file_db_data"
    candidates = [Path(ref), file_db_dir / ref]
    # Akonadi shards file_db_data into two-digit subdirectories or flat files
    for cand in candidates:
        if cand.is_file():
            try:
                return cand.read_text(encoding="utf-8", errors="replace")
            except OSError:
                return ""
    return ""


def fetch_events_from_akonadi_db(
    req_start: dt.date,
    req_end: dt.date,
    calendar_filter: list[str] | None = None,
    config_path: Path | None = None,
) -> dict[str, Any] | None:
    """Query calendars and VEVENT payloads directly from Akonadi DB. Returns None if unavailable."""
    db_cfg = read_akonadi_db_config(config_path)
    if not db_cfg:
        return None

    avail, calendars, cal_err = list_calendars_from_akonadi_db(config_path)
    if not avail:
        return None

    cal_by_id = {c["id"]: c for c in calendars}
    filter_ids = [cid.strip() for cid in (calendar_filter or []) if cid.strip()]
    numeric_filter: list[str] = []
    for cid in filter_ids:
        if cid.isdigit() and cid in cal_by_id:
            numeric_filter.append(cid)

    raw_rows: list[tuple[str, int, str]] = []
    errors: list[str] = []
    if cal_err:
        errors.append(cal_err)

    if filter_ids and not numeric_filter:
        return {
            "available": True,
            "backend": "akonadi-db",
            "akonadiPending": False,
            "calendars": calendars,
            "events": [],
        }

    if db_cfg["driver"] == "QMYSQL":
        where_cal = f"AND p.collectionId IN ({','.join(numeric_filter)}) " if numeric_filter else ""
        sql = (
            "SELECT p.collectionId, pt.storage, HEX(pt.data) "
            "FROM pimitemtable p "
            "JOIN mimetypetable mt ON mt.id = p.mimeTypeId "
            "JOIN parttable pt ON pt.pimItemId = p.id "
            "JOIN parttypetable ptt ON ptt.id = pt.partTypeId "
            f"WHERE mt.name = '{EVENT_MIMETYPE}' "
            "AND ptt.ns = 'PLD' AND ptt.name = 'RFC822' "
            f"{where_cal}"
            "ORDER BY p.collectionId, p.id;"
        )
        ok, stdout, err = _run_mysql_query(db_cfg, sql, timeout=20)
        if not ok:
            return None
        for line in stdout.splitlines():
            if not line.strip():
                continue
            parts = line.split("\t")
            if len(parts) < 3:
                continue
            cid = parts[0].strip()
            try:
                storage = int(parts[1].strip())
            except ValueError:
                storage = 0
            hex_data = parts[2].strip()
            try:
                payload = bytes.fromhex(hex_data).decode("utf-8", errors="replace")
            except ValueError:
                continue
            if storage == 1:
                payload = _read_external_akonadi_part(payload)
            if payload:
                raw_rows.append((cid, storage, payload))

    elif db_cfg["driver"] == "QSQLITE":
        try:
            conn = sqlite3.connect(f"file:{db_cfg['database']}?mode=ro", uri=True, timeout=10.0)
            try:
                cur = conn.cursor()
                where_cal = f"AND p.collectionId IN ({','.join(numeric_filter)}) " if numeric_filter else ""
                cur.execute(
                    f"""
                    SELECT p.collectionId, pt.storage, pt.data
                    FROM pimitemtable p
                    JOIN mimetypetable mt ON mt.id = p.mimeTypeId
                    JOIN parttable pt ON pt.pimItemId = p.id
                    JOIN parttypetable ptt ON ptt.id = pt.partTypeId
                    WHERE mt.name = ? AND ptt.ns = 'PLD' AND ptt.name = 'RFC822'
                    {where_cal}
                    ORDER BY p.collectionId, p.id
                    """,
                    (EVENT_MIMETYPE,),
                )
                for row in cur.fetchall():
                    cid = str(row[0])
                    storage = int(row[1] or 0)
                    raw_val = row[2]
                    payload = raw_val.decode("utf-8", errors="replace") if isinstance(raw_val, bytes) else str(raw_val or "")
                    if storage == 1:
                        payload = _read_external_akonadi_part(payload)
                    if payload:
                        raw_rows.append((cid, storage, payload))
            finally:
                conn.close()
        except sqlite3.Error:
            return None

    # Group payloads per calendar so RECURRENCE-ID overrides work across VEVENTs in the same calendar
    ics_by_cal: dict[str, list[str]] = {}
    for cid, _storage, payload in raw_rows:
        if cid in cal_by_id:
            ics_by_cal.setdefault(cid, []).append(payload)

    all_events: list[dict[str, Any]] = []
    for cid, payloads in ics_by_cal.items():
        cal = cal_by_id[cid]
        combined_ics = "\n".join(payloads)
        all_events.extend(
            parse_ics_events(
                combined_ics,
                req_start,
                req_end,
                calendar_id=cal["id"],
                calendar_name=cal["name"],
                color=cal["color"],
            )
        )

    all_events.sort(key=lambda e: (e["date"], not e["isAllDay"], e["start"], e["title"]))
    result: dict[str, Any] = {
        "available": True,
        "backend": "akonadi-db",
        "akonadiPending": False,
        "calendars": calendars,
        "events": all_events,
    }
    if errors:
        result["error"] = "; ".join(errors)
    return result


# ---------------------------------------------------------------------------
# RFC 5545 iCalendar (VEVENT + RRULE + TZID + EXDATE) Parser
# ---------------------------------------------------------------------------

def _unfold_ics(text: str) -> list[str]:
    normalized = text.replace("\r\n", "\n").replace("\r", "\n")
    unfolded = re.sub(r"\n[ \t]", "", normalized)
    return unfolded.splitlines()


def _unescape_ics_text(value: str) -> str:
    return (
        value.replace("\\n", "\n")
        .replace("\\N", "\n")
        .replace("\\,", ",")
        .replace("\\;", ";")
        .replace("\\\\", "\\")
    )


def _split_ics_prop(line: str) -> tuple[str, dict[str, str], str] | None:
    # Split on first unquoted ':'
    in_quotes = False
    colon_idx = -1
    for idx, ch in enumerate(line):
        if ch == '"':
            in_quotes = not in_quotes
        elif ch == ":" and not in_quotes:
            colon_idx = idx
            break
    if colon_idx <= 0:
        return None

    left = line[:colon_idx]
    value = line[colon_idx + 1 :]
    parts = left.split(";")
    name = parts[0].strip().upper()
    params: dict[str, str] = {}
    for p in parts[1:]:
        if "=" in p:
            k, v = p.split("=", 1)
            params[k.strip().upper()] = v.strip().strip('"')
    return name, params, value


def _parse_ics_datetime(value: str, params: dict[str, str]) -> tuple[dt.datetime | dt.date | None, bool]:
    raw = value.strip()
    if not raw:
        return None, False

    val_type = params.get("VALUE", "").upper()
    if val_type == "DATE" or re.fullmatch(r"\d{8}", raw):
        try:
            d = dt.datetime.strptime(raw[:8], "%Y%m%d").date()
            return d, True
        except ValueError:
            return None, False

    tzid = params.get("TZID", "").strip().lstrip("/")
    is_utc = raw.endswith("Z")
    clean = raw.rstrip("Z")

    parsed: dt.datetime | None = None
    for fmt in ("%Y%m%dT%H%M%S", "%Y%m%dT%H%M"):
        try:
            parsed = dt.datetime.strptime(clean, fmt)
            break
        except ValueError:
            continue
    if parsed is None:
        return None, False

    local_tz = _local_tz()
    if is_utc:
        parsed = parsed.replace(tzinfo=dt.timezone.utc).astimezone(local_tz).replace(tzinfo=None)
    elif tzid:
        try:
            src_tz = ZoneInfo(tzid)
            parsed = parsed.replace(tzinfo=src_tz).astimezone(local_tz).replace(tzinfo=None)
        except (ZoneInfoNotFoundError, KeyError, ValueError):
            pass

    return parsed, False


def _parse_ics_duration(value: str) -> dt.timedelta | None:
    m = re.fullmatch(
        r"([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?",
        value.strip().upper(),
    )
    if not m:
        return None
    sign = -1 if m.group(1) == "-" else 1
    weeks = int(m.group(2) or 0)
    days = int(m.group(3) or 0)
    hours = int(m.group(4) or 0)
    minutes = int(m.group(5) or 0)
    seconds = int(m.group(6) or 0)
    return sign * dt.timedelta(weeks=weeks, days=days, hours=hours, minutes=minutes, seconds=seconds)


def _parse_rrule(rrule_str: str) -> dict[str, str]:
    result: dict[str, str] = {}
    for part in rrule_str.strip().split(";"):
        if "=" in part:
            k, v = part.split("=", 1)
            result[k.strip().upper()] = v.strip().upper()
    return result


def _parse_until_date(until_str: str) -> dt.date | None:
    parsed, is_date = _parse_ics_datetime(until_str, {})
    if parsed is None:
        return None
    if is_date:
        return parsed if isinstance(parsed, dt.date) else parsed.date()
    return parsed.date() if isinstance(parsed, dt.datetime) else parsed


def _nth_weekday_in_month(year: int, month: int, weekday: int, ordinal: int | None) -> list[dt.date]:
    days_in_month = pycal.monthrange(year, month)[1]
    matches = [
        dt.date(year, month, day)
        for day in range(1, days_in_month + 1)
        if dt.date(year, month, day).weekday() == weekday
    ]
    if ordinal is None:
        return matches
    if ordinal > 0 and ordinal <= len(matches):
        return [matches[ordinal - 1]]
    if ordinal < 0 and abs(ordinal) <= len(matches):
        return [matches[ordinal]]
    return []


def _expand_rrule_dates(
    start_date: dt.date,
    rrule: dict[str, str],
    req_start: dt.date,
    req_end: dt.date,
) -> list[dt.date]:
    freq = rrule.get("FREQ", "")
    if freq not in {"DAILY", "WEEKLY", "MONTHLY", "YEARLY"}:
        return [start_date] if req_start <= start_date <= req_end else []

    try:
        interval = max(1, int(rrule.get("INTERVAL", "1")))
    except ValueError:
        interval = 1

    count_limit: int | None = None
    if "COUNT" in rrule:
        try:
            count_limit = max(1, int(rrule["COUNT"]))
        except ValueError:
            count_limit = None

    until_date = _parse_until_date(rrule["UNTIL"]) if "UNTIL" in rrule else None
    window_end = min(req_end, until_date) if until_date else req_end
    if window_end < start_date:
        return []

    byday_tokens = [t.strip() for t in rrule.get("BYDAY", "").split(",") if t.strip()]
    bymonth = [int(m) for m in rrule.get("BYMONTH", "").split(",") if m.strip().isdigit()]
    bymonthday = [
        int(d)
        for d in rrule.get("BYMONTHDAY", "").split(",")
        if re.fullmatch(r"-?\d+", d.strip())
    ]

    occurrences: list[dt.date] = []
    emitted_total = 0
    max_iters = 20000

    def accept_date(d: dt.date) -> bool:
        nonlocal emitted_total
        if d < start_date:
            return True
        if until_date and d > until_date:
            return False
        if d > window_end:
            return False
        emitted_total += 1
        if d >= req_start:
            occurrences.append(d)
        if count_limit is not None and emitted_total >= count_limit:
            return False
        return True

    if freq == "DAILY":
        cur = start_date
        if count_limit is None and req_start > start_date:
            delta_days = (req_start - start_date).days
            skip_steps = max(0, (delta_days // interval) - 1)
            cur = start_date + dt.timedelta(days=skip_steps * interval)
        steps = 0
        while cur <= window_end and steps < max_iters:
            steps += 1
            if not accept_date(cur):
                break
            cur += dt.timedelta(days=interval)

    elif freq == "WEEKLY":
        target_weekdays = (
            sorted({WEEKDAY_MAP[t[-2:]] for t in byday_tokens if t[-2:] in WEEKDAY_MAP})
            if byday_tokens
            else [start_date.weekday()]
        )
        # Week anchor (Monday of start_date's week)
        week_start = start_date - dt.timedelta(days=start_date.weekday())
        if count_limit is None and req_start > start_date:
            delta_weeks = (req_start - week_start).days // 7
            skip_weeks = max(0, (delta_weeks // interval) - 1)
            week_start += dt.timedelta(weeks=skip_weeks * interval)
        steps = 0
        done = False
        while week_start <= window_end and not done and steps < max_iters:
            steps += 1
            for wd in target_weekdays:
                cand = week_start + dt.timedelta(days=wd)
                if cand < start_date:
                    continue
                if cand > window_end:
                    done = True
                    break
                if not accept_date(cand):
                    done = True
                    break
            week_start += dt.timedelta(weeks=interval)

    elif freq == "MONTHLY":
        year = start_date.year
        month = start_date.month
        steps = 0
        done = False
        while dt.date(year, month, 1) <= window_end and not done and steps < max_iters:
            steps += 1
            cands: list[dt.date] = []
            days_in_m = pycal.monthrange(year, month)[1]
            if byday_tokens:
                for tok in byday_tokens:
                    m_tok = re.fullmatch(r"([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)", tok)
                    if m_tok:
                        ord_val = int(m_tok.group(1)) if m_tok.group(1) else None
                        cands.extend(_nth_weekday_in_month(year, month, WEEKDAY_MAP[m_tok.group(2)], ord_val))
            elif bymonthday:
                for md in bymonthday:
                    day_num = md if md > 0 else (days_in_m + 1 + md)
                    if 1 <= day_num <= days_in_m:
                        cands.append(dt.date(year, month, day_num))
            elif start_date.day <= days_in_m:
                cands.append(dt.date(year, month, start_date.day))

            for cand in sorted(set(cands)):
                if cand < start_date:
                    continue
                if cand > window_end:
                    done = True
                    break
                if not accept_date(cand):
                    done = True
                    break

            total_months = (year * 12 + (month - 1)) + interval
            year, month = divmod(total_months, 12)
            month += 1

    elif freq == "YEARLY":
        year = start_date.year
        if count_limit is None and req_start.year > start_date.year:
            skip_years = max(0, ((req_start.year - start_date.year) // interval) - 1)
            year += skip_years * interval
        months_list = bymonth or [start_date.month]
        steps = 0
        done = False
        while dt.date(year, 1, 1) <= window_end and not done and steps < max_iters:
            steps += 1
            cands = []
            for mo in sorted(set(months_list)):
                if not (1 <= mo <= 12):
                    continue
                days_in_m = pycal.monthrange(year, mo)[1]
                if byday_tokens:
                    for tok in byday_tokens:
                        m_tok = re.fullmatch(r"([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)", tok)
                        if m_tok:
                            ord_val = int(m_tok.group(1)) if m_tok.group(1) else None
                            cands.extend(_nth_weekday_in_month(year, mo, WEEKDAY_MAP[m_tok.group(2)], ord_val))
                elif bymonthday:
                    for md in bymonthday:
                        day_num = md if md > 0 else (days_in_m + 1 + md)
                        if 1 <= day_num <= days_in_m:
                            cands.append(dt.date(year, mo, day_num))
                elif start_date.day <= days_in_m:
                    cands.append(dt.date(year, mo, start_date.day))

            for cand in sorted(set(cands)):
                if cand < start_date:
                    continue
                if cand > window_end:
                    done = True
                    break
                if not accept_date(cand):
                    done = True
                    break

            year += interval

    return occurrences


def parse_ics_events(
    ics_text: str,
    req_start: dt.date,
    req_end: dt.date,
    calendar_id: str = "",
    calendar_name: str = "",
    color: str = "",
) -> list[dict[str, Any]]:
    """Parse RFC 5545 VCALENDAR text into normalized, expanded event dicts."""
    effective_color = color or color_for_calendar(calendar_id)
    lines = _unfold_ics(ics_text)

    stack: list[str] = []
    vevents: list[dict[str, Any]] = []
    cur: dict[str, Any] | None = None

    for raw_line in lines:
        stripped = raw_line.strip()
        if not stripped:
            continue
        upper = stripped.upper()
        if upper.startswith("BEGIN:"):
            comp = upper.split(":", 1)[1].strip()
            stack.append(comp)
            if comp == "VEVENT" and len(stack) >= 1 and (len(stack) == 1 or stack[-2] == "VCALENDAR"):
                cur = {"exdates": []}
            continue
        if upper.startswith("END:"):
            comp = upper.split(":", 1)[1].strip()
            if comp == "VEVENT" and cur is not None and stack and stack[-1] == "VEVENT":
                vevents.append(cur)
                cur = None
            if stack and stack[-1] == comp:
                stack.pop()
            continue

        # Only parse direct properties of VEVENT (skip nested VALARM / VTIMEZONE!)
        if cur is None or not stack or stack[-1] != "VEVENT":
            continue

        parsed_prop = _split_ics_prop(raw_line)
        if not parsed_prop:
            continue
        prop_name, params, prop_val = parsed_prop

        if prop_name == "EXDATE":
            for item in prop_val.split(","):
                ex_dt, ex_is_date = _parse_ics_datetime(item, params)
                if ex_dt is not None:
                    cur["exdates"].append(ex_dt if ex_is_date else ex_dt.date())  # type: ignore[union-attr]
        elif prop_name in {"UID", "SUMMARY", "LOCATION", "DESCRIPTION", "STATUS", "RRULE", "DURATION"}:
            cur[prop_name] = prop_val
        elif prop_name in {"DTSTART", "DTEND", "RECURRENCE-ID"}:
            cur[prop_name] = (prop_val, params)

    # Track RECURRENCE-ID overrides so master RRULE events don't duplicate overridden dates
    override_dates_by_uid: dict[str, set[dt.date]] = {}
    for ev in vevents:
        uid = _unescape_ics_text(ev.get("UID", "")).strip()
        if uid and "RECURRENCE-ID" in ev:
            rec_val, rec_params = ev["RECURRENCE-ID"]
            rec_dt, rec_is_date = _parse_ics_datetime(rec_val, rec_params)
            if rec_dt is not None:
                rec_d = rec_dt if rec_is_date else rec_dt.date()  # type: ignore[union-attr]
                override_dates_by_uid.setdefault(uid, set()).add(rec_d)

    events: list[dict[str, Any]] = []
    for ev in vevents:
        if ev.get("STATUS", "").strip().upper() == "CANCELLED":
            continue
        if "DTSTART" not in ev:
            continue

        dtstart_raw, dtstart_params = ev["DTSTART"]
        start_val, is_all_day = _parse_ics_datetime(dtstart_raw, dtstart_params)
        if start_val is None:
            continue

        uid = _unescape_ics_text(ev.get("UID", "")).strip()
        title = _unescape_ics_text(ev.get("SUMMARY", "")).strip()
        location = _unescape_ics_text(ev.get("LOCATION", "")).strip()
        description = _unescape_ics_text(ev.get("DESCRIPTION", "")).strip()

        if is_all_day:
            assert isinstance(start_val, dt.date)
            start_d = start_val
            if "DTEND" in ev:
                end_raw, end_params = ev["DTEND"]
                end_val, end_is_date = _parse_ics_datetime(end_raw, end_params)
                if end_val is not None:
                    end_d_raw = end_val if end_is_date else end_val.date()  # type: ignore[union-attr]
                    end_d = end_d_raw - dt.timedelta(days=1) if end_d_raw > start_d else start_d
                else:
                    end_d = start_d
            elif "DURATION" in ev:
                dur = _parse_ics_duration(ev["DURATION"])
                days_span = max(1, dur.days) if dur else 1
                end_d = start_d + dt.timedelta(days=days_span - 1)
            else:
                end_d = start_d
            span_days = max(0, (end_d - start_d).days)
            start_time = dt.time(0, 0, 0)
            end_time = dt.time(23, 59, 59)
        else:
            assert isinstance(start_val, dt.datetime)
            start_d = start_val.date()
            start_time = start_val.time()
            if "DTEND" in ev:
                end_raw, end_params = ev["DTEND"]
                end_val, end_is_date = _parse_ics_datetime(end_raw, end_params)
                if isinstance(end_val, dt.datetime):
                    end_dt = end_val
                elif isinstance(end_val, dt.date):
                    end_dt = dt.datetime.combine(end_val, start_time)
                else:
                    end_dt = start_val
            elif "DURATION" in ev:
                dur = _parse_ics_duration(ev["DURATION"])
                end_dt = start_val + dur if dur else start_val
            else:
                end_dt = start_val
            if end_dt < start_val:
                end_dt = start_val
            end_d = end_dt.date()
            # Timed event ending exactly at 00:00 on next day belongs only to start_d unless multi-day
            if end_dt.time() == dt.time(0, 0, 0) and end_d > start_d:
                end_d = end_d - dt.timedelta(days=1)
            span_days = max(0, (end_d - start_d).days)
            end_time = end_dt.time()

        exdates = set(ev.get("exdates", []))
        is_recurring = "RRULE" in ev or "RECURRENCE-ID" in ev
        if "RRULE" in ev:
            rrule = _parse_rrule(ev["RRULE"])
            # Expand from slightly before req_start so multi-day recurring events spanning into req_start appear
            search_start = req_start - dt.timedelta(days=span_days)
            occ_starts = _expand_rrule_dates(start_d, rrule, search_start, req_end)
            overrides = override_dates_by_uid.get(uid, set())
            occ_starts = [d for d in occ_starts if d not in exdates and d not in overrides]
        else:
            occ_starts = [start_d] if start_d not in exdates else []

        for occ_start_d in occ_starts:
            occ_end_d = occ_start_d + dt.timedelta(days=span_days)
            if is_all_day:
                start_iso = f"{occ_start_d.isoformat()}T00:00:00"
                end_iso = f"{occ_end_d.isoformat()}T23:59:59"
            else:
                start_iso = dt.datetime.combine(occ_start_d, start_time).isoformat()
                end_iso = dt.datetime.combine(occ_end_d, end_time).isoformat()

            events.extend(
                _expand_event(
                    uid=uid,
                    title=title,
                    start_d=occ_start_d,
                    end_d=occ_end_d,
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
                    is_recurring=is_recurring,
                )
            )

    return events


# ---------------------------------------------------------------------------
# Tier 2: konsolekalendar CLI Backend
# ---------------------------------------------------------------------------

def run_konsolekalendar(args: list[str], timeout: int = 15) -> tuple[int, str, str]:
    """Execute konsolekalendar with the given arguments and return (rc, stdout, stderr)."""
    binary = shutil.which("konsolekalendar")
    if not binary:
        return 127, "", MISSING_BACKEND_REASON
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

        match = re.match(r"^([A-Za-z0-9_.-]+)\s*(?::|-|\|)\s*(.+)$", line)
        if match:
            cal_id, cal_name = match.group(1).strip(), match.group(2).strip()
        else:
            match_ws = re.match(r"^(\d+)\s{2,}(.+)$", line)
            if match_ws:
                cal_id, cal_name = match_ws.group(1).strip(), match_ws.group(2).strip()
            else:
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
    is_recurring: bool = False,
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
                "isRecurring": is_recurring,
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

        date_matches = re.findall(r"\d{4}-\d{2}-\d{2}", date_val)
        if date_matches:
            start_d_str = date_matches[0]
            if len(date_matches) > 1:
                end_d_str = date_matches[1]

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
        text_events = parse_text_events(
            stdout,
            req_start,
            req_end,
            calendar_id=calendar_id,
            calendar_name=calendar_name,
            color=color,
        )
        return text_events, None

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


# ---------------------------------------------------------------------------
# Tier 3: Local iCalendar (.ics) Fallback
# ---------------------------------------------------------------------------

def discover_local_ics_files() -> list[dict[str, str]]:
    """Discover local KOrganizer / akonadi_ical_resource .ics files."""
    candidates: list[tuple[str, str, Path]] = []
    std_ics = _xdg_data_home() / "apps" / "korganizer" / "std.ics"
    if std_ics.is_file():
        candidates.append(("ics-std", "Personal Calendar", std_ics))

    akonadi_cfg_dir = _xdg_config_home() / "akonadi"
    for cfg in sorted(akonadi_cfg_dir.glob("agent_config_akonadi_ical_resource_*")):
        if cfg.name.endswith("_changes.dat"):
            continue
        cp = configparser.ConfigParser(interpolation=None)
        try:
            cp.read(cfg, encoding="utf-8")
            raw_path = cp.get("General", "Path", fallback="").strip()
            if raw_path.startswith("file://"):
                raw_path = raw_path[7:]
            if raw_path and Path(raw_path).is_file():
                cal_id = cfg.name.replace("agent_config_", "")
                display = cp.get("General", "DisplayName", fallback="").strip() or Path(raw_path).stem
                candidates.append((cal_id, display, Path(raw_path)))
        except (configparser.Error, OSError):
            continue

    seen_paths: set[Path] = set()
    calendars: list[dict[str, str]] = []
    for cid, cname, path in candidates:
        resolved = path.resolve()
        if resolved in seen_paths:
            continue
        seen_paths.add(resolved)
        calendars.append(
            {
                "id": cid,
                "name": cname,
                "color": color_for_calendar(cid),
                "path": str(resolved),
            }
        )
    return calendars


# ---------------------------------------------------------------------------
# Public Entry Points
# ---------------------------------------------------------------------------

def ensure_akonadi_started() -> bool:
    """Trigger `akonadictl start` non-blockingly if Akonadi is not running yet."""
    akonadictl = shutil.which("akonadictl")
    if not akonadictl:
        return False
    try:
        subprocess.Popen(
            [akonadictl, "start"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return True
    except OSError:
        return False


def list_calendars(ensure_akonadi: bool = False) -> dict[str, Any]:
    """List Akonadi calendars via DB -> konsolekalendar -> local .ics fallback."""
    akonadi_configured = read_akonadi_db_config() is not None
    avail_db, db_cals, db_err = list_calendars_from_akonadi_db()
    if avail_db:
        out: dict[str, Any] = {
            "available": True,
            "backend": "akonadi-db",
            "akonadiPending": False,
            "calendars": db_cals,
        }
        if db_err:
            out["error"] = db_err
        return out

    if akonadi_configured and ensure_akonadi:
        ensure_akonadi_started()

    if shutil.which("konsolekalendar"):
        rc, stdout, stderr = run_konsolekalendar(["--list-calendars"])
        if rc != 0:
            return {
                "available": True,
                "backend": "konsolekalendar",
                "akonadiPending": akonadi_configured,
                "calendars": [],
                "error": stderr.strip() or f"konsolekalendar exited with status {rc}",
            }
        return {
            "available": True,
            "backend": "konsolekalendar",
            "akonadiPending": False,
            "calendars": parse_calendars_output(stdout),
        }

    local_ics = discover_local_ics_files()
    if local_ics:
        return {
            "available": True,
            "backend": "ics-fallback",
            "akonadiPending": akonadi_configured,
            "calendars": [
                {"id": c["id"], "name": c["name"], "color": c["color"]}
                for c in local_ics
            ],
        }

    return {
        "available": False,
        "backend": "none",
        "akonadiPending": akonadi_configured,
        "calendars": [],
        "reason": MISSING_BACKEND_REASON,
    }


def fetch_events(
    start_str: str,
    end_str: str,
    calendar_filter: list[str] | None = None,
    ensure_akonadi: bool = False,
) -> dict[str, Any]:
    """Fetch events for [start_str, end_str] using Akonadi DB -> konsolekalendar -> .ics."""
    req_start = _parse_date(start_str)
    req_end = _parse_date(end_str)
    if req_start is None or req_end is None or req_end < req_start:
        return {
            "available": bool(read_akonadi_db_config() or shutil.which("konsolekalendar")),
            "backend": "none",
            "akonadiPending": False,
            "calendars": [],
            "events": [],
            "error": f"Invalid date range: start={start_str!r}, end={end_str!r}",
        }

    akonadi_configured = read_akonadi_db_config() is not None

    # Tier 1: Direct Akonadi DB
    db_result = fetch_events_from_akonadi_db(req_start, req_end, calendar_filter=calendar_filter)
    if db_result is not None:
        return db_result

    if akonadi_configured and ensure_akonadi:
        ensure_akonadi_started()

    # Tier 2: konsolekalendar
    if shutil.which("konsolekalendar"):
        rc, stdout, stderr = run_konsolekalendar(["--list-calendars"])
        calendars = parse_calendars_output(stdout) if rc == 0 else []
        errors: list[str] = []
        if rc != 0:
            errors.append(stderr.strip() or f"konsolekalendar exited with status {rc}")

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
            "backend": "konsolekalendar",
            "akonadiPending": bool(akonadi_configured and errors and not all_events),
            "calendars": calendars,
            "events": all_events,
        }
        if errors:
            result["error"] = "; ".join(errors)
        return result

    # Tier 3: Local .ics fallback
    local_ics = discover_local_ics_files()
    if local_ics:
        filter_set = {cid.strip() for cid in (calendar_filter or []) if cid.strip()}
        all_events = []
        for cal in local_ics:
            if filter_set and cal["id"] not in filter_set:
                continue
            try:
                content = Path(cal["path"]).read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            all_events.extend(
                parse_ics_events(
                    content,
                    req_start,
                    req_end,
                    calendar_id=cal["id"],
                    calendar_name=cal["name"],
                    color=cal["color"],
                )
            )
        all_events.sort(key=lambda e: (e["date"], not e["isAllDay"], e["start"], e["title"]))
        return {
            "available": True,
            "backend": "ics-fallback",
            "akonadiPending": akonadi_configured,
            "calendars": [
                {"id": c["id"], "name": c["name"], "color": c["color"]}
                for c in local_ics
            ],
            "events": all_events,
        }

    return {
        "available": False,
        "backend": "none",
        "akonadiPending": akonadi_configured,
        "calendars": [],
        "events": [],
        "reason": MISSING_BACKEND_REASON,
    }


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Akonadi / Merkuro Calendar JSON bridge",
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
    parser.add_argument(
        "--ensure-akonadi",
        action="store_true",
        help="Start Akonadi asynchronously via akonadictl if configured but not yet running",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)

    if args.list_calendars:
        payload = list_calendars(ensure_akonadi=args.ensure_akonadi)
    else:
        if not args.start or not args.end:
            payload = {
                "available": bool(read_akonadi_db_config() or shutil.which("konsolekalendar")),
                "backend": "none",
                "akonadiPending": False,
                "calendars": [],
                "events": [],
                "error": "--start and --end are required with --events",
            }
        else:
            cal_ids = [c for c in args.calendars.split(",") if c.strip()] if args.calendars else None
            payload = fetch_events(
                args.start,
                args.end,
                calendar_filter=cal_ids,
                ensure_akonadi=args.ensure_akonadi,
            )

    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
