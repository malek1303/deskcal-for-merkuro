# Merkuro Calendar Plasma 6 Widget (`io.github.malek1303.merkurocalendar`)

A native KDE Plasma 6 desktop widget (Plasmoid) that displays a customizable monthly schedule view and day agenda synced directly with **Merkuro Calendar** through KDE's **Akonadi** PIM backend—no Google Cloud API keys, OAuth flows, or C++ compilation required.

## Features

- **Native Plasma 6 / Qt 6 Widget:** Registers directly in **Enter Edit Mode → Add Widgets** under *Date and Time*, and uses `Kirigami.Theme` colors so it adapts automatically to your Plasma color scheme and translucency.
- **Direct Akonadi / Merkuro Integration:**
  - **Primary native bridge:** `org.kde.plasma.workspace.calendar` (`EventPluginsManager` with `pimevents`) loads Akonadi calendar events and colors natively in QML.
  - **Enriched metadata & per-calendar bridge:** Zero-dependency Python 3 helper (`akonadi_bridge.py`) wraps `konsolekalendar` to provide calendar names/IDs, locations, descriptions, recurring indicators, and per-calendar filtering—falling back gracefully to `pimevents` when `akonadi-calendar-tools` is not installed.
- **Monthly Grid & Integrated Agenda:**
  - Month/Year header with Previous/Today/Next navigation, manual Refresh, and an **Open Merkuro** button.
  - 7-column month grid with optional ISO week numbers, muted out-of-month days, today highlight badge, and three day-cell indicator styles (**Title pills**, **Colored dots**, **Event count badge**).
  - Click any day to inspect its schedule in the integrated Agenda pane (`Below`, `Side-by-side`, or `Grid-only` with double-click expansion).
  - Panel fallback (`compactRepresentation`) showing today's date and event count badge.
- **Native Multi-Tab Settings:** Configure General behavior, Appearance, and Akonadi Calendar filters directly from Plasma's widget settings dialog.

## Requirements (Arch Linux)

- KDE Plasma 6 (`plasma-workspace`)
- `merkuro`
- `kdepim-addons` (provides Plasma's `pimevents` calendar plugin)
- `akonadi-calendar-tools` *(optional but recommended for per-calendar filtering and locations/calendar badges via `konsolekalendar`)*

## Installation

Clone the repository and run the setup script:

```bash
git clone https://github.com/malek1303/plasma-merkuro-calendar.git
cd plasma-merkuro-calendar
./setup.sh
```

Or using `make`:

```bash
make install
```

### Setup Options

- `./setup.sh --dev` (or `make dev`): Symlinks `package/` into `~/.local/share/plasma/plasmoids/io.github.malek1303.merkurocalendar` so QML/script edits take effect on reload without re-installing.
- `./setup.sh --no-deps`: Skips checking/installing Arch Linux packages via `pacman`.
- `./setup.sh --no-restart`: Skips restarting `plasma-plasmashell.service`.

After installation, right-click your desktop → **Enter Edit Mode** → **Add Widgets…** and search for **Merkuro Calendar**.

## Updating

Pull the latest changes, run the test suite, upgrade the widget while keeping your existing settings, and reload Plasma Shell with one command:

```bash
./update.sh
# or
make update
```

## Previewing & Development

Test the widget standalone in a window without restarting Plasma Shell:

```bash
make preview
# or
plasmawindowed io.github.malek1303.merkurocalendar
```

Run the unit test suite and QML linter:

```bash
make test
make lint
```

## Uninstalling

```bash
./uninstall.sh
# or
make uninstall
```

## Troubleshooting

- **Widget doesn't show events:** Verify Akonadi is running (`akonadictl status`) and that your calendar accounts are enabled in Merkuro Calendar.
- **Calendar filter tab says `konsolekalendar` is missing:** Install `akonadi-calendar-tools` (`sudo pacman -S akonadi-calendar-tools`). Even without it, all Akonadi events still display via KDE's native `pimevents` plugin.

## License

Licensed under the [GPL-3.0-or-later](LICENSE).
