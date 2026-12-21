# Changelog

All notable changes to **deskcal-for-merkuro** (`io.github.malek1303.merkurocalendar`) are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.1] - 2026-12-21

### Fixed
- Fixed a cold-boot startup race where the widget loaded with no events until manually refreshed because `plasmashell` started before Akonadi / MariaDB finished creating its socket:
  - Added `akonadiPending` detection and an `--ensure-akonadi` flag in `akonadi_bridge.py` to launch `akonadictl start` non-blockingly when Akonadi is configured but not yet reachable.
  - Debounced and serialized bridge requests in `EventStore.qml` (`bridgeDebounceTimer`, `activeBridgeSource`, `pendingBridgeRefetch`).
  - Added automatic startup retry backoff (`2s → 30s`, up to ~95s) without overwriting already-loaded events with an empty fallback.
  - Added a one-shot 30-second post-boot sync after the first successful DB read to pick up late remote calendar updates.
  - Updated `ConfigCalendars.qml` to pass `--ensure-akonadi` and automatically retry while Akonadi starts up.

### Added
- Automated GitHub Actions release workflow (`.github/workflows/release.yml`) that runs unit tests, packages the `.plasmoid`, and publishes GitHub Releases on `v*` tags.
- Pinned KDE Plasma 6 desktop screenshot in `README.md`.
- Unit tests covering `akonadiPending`, `--ensure-akonadi`, and `EventStore.qml` startup retry wiring.

## [0.1.0] - 2026-12-09

### Added
- Initial release of **deskcal-for-merkuro** (`io.github.malek1303.merkurocalendar`), a native KDE Plasma 6 / Qt 6 desktop widget synced directly with Merkuro Calendar via Akonadi (zero OAuth, zero C++ compilation).
- 3-tier Akonadi backend in `akonadi_bridge.py` (Python 3 stdlib only):
  - Direct Akonadi database queries (`QMYSQL` / `QSQLITE`) with `ENTITYDISPLAY` names, `collectioncolor` hex colors, and RFC 5545 `VEVENT` / `RRULE` / `TZID` / `EXDATE` / `RECURRENCE-ID` parsing.
  - `konsolekalendar` CLI fallback (`akonadi-calendar-tools`).
  - Local KOrganizer / `akonadi_ical_resource` `.ics` fallback alongside Plasma's native `pimevents` plugin.
- Unified rounded hairline month grid with dynamic 5- or 6-week row calculation, circular today badge, and `Kirigami.Theme` integration.
- Compact day cells guaranteeing 3+ visible single-line event pills per day on multi-event days, adaptive 2-line wrapping for single-event days, and rounded inset accent bars.
- Native per-pill and `+N` overflow `PlasmaCore.ToolTipArea` hover tooltips with non-stealing `TapHandler` / `HoverHandler` pointer handling.
- Sleek collapsible bottom agenda strip with matching expand (`go-up`) and collapse (`go-down`) chevrons, plus side-by-side and grid-only layouts.
- Compact panel representation (`compactRepresentation`) with today's day number and event count badge.
- Native multi-tab KCM settings (`General`, `Appearance`, `Calendars`).
- Lifecycle scripts (`setup.sh`, `update.sh`, `uninstall.sh`), `Makefile` (including `.plasmoid` `package` target), unit test suite, GPL-3.0-or-later license, and screenshots.

[Unreleased]: https://github.com/malek1303/deskcal-for-merkuro/compare/v0.1.1...HEAD
[0.1.1]: https://github.com/malek1303/deskcal-for-merkuro/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/malek1303/deskcal-for-merkuro/releases/tag/v0.1.0
