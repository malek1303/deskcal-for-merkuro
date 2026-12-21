# deskcal-for-merkuro

![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?style=flat-square&logo=kde&logoColor=white)
![QML](https://img.shields.io/badge/UI-QML%20%2F%20Qt%206-41cd52?style=flat-square&logo=qt&logoColor=white)
![Python](https://img.shields.io/badge/Bridge-Python%203%20stdlib-3776ab?style=flat-square&logo=python&logoColor=white)
![Akonadi](https://img.shields.io/badge/Backend-Akonadi%20%2F%20Merkuro-f67400?style=flat-square)
![License](https://img.shields.io/badge/License-GPL--3.0-green.svg?style=flat-square)

**deskcal-for-merkuro** (`io.github.malek1303.merkurocalendar`) is a native **KDE Plasma 6** desktop widget that brings your **Merkuro Calendar** schedule straight onto your wallpaper—with zero Google Cloud API keys, zero OAuth logins, and zero C++ compilation.

Built to feel like a first-class Plasma widget, it automatically adapts to your active Plasma color scheme and translucency while displaying your real Akonadi calendars, event colors, times, and locations right on your desktop.

---

## Screenshots

**Pinned on KDE Plasma 6 Desktop**

![Pinned on KDE Plasma 6 Desktop](docs/screenshots/Screenshot_20261209_011524.png)

| Compact Month View | Expanded Bottom Agenda |
| :---: | :---: |
| ![Compact Month View](docs/screenshots/month-view.png) | ![Expanded Bottom Agenda](docs/screenshots/agenda-expanded.png) |

**Side-by-Side Agenda Layout**

![Side-by-Side Agenda Layout](docs/screenshots/side-by-side.png)

---

## Features & Capabilities

### 1. Monthly Desktop Grid Built for Readability
* **Smart 5- or 6-Week Layout:** Automatically renders 5 rows when a month fits (giving cells 20% more vertical space) and 6 rows when needed.
* **Adaptive Event Pills:** Displays 1–2 events with 2-line wrapped titles when space permits, and automatically switches to stacked single-line pills so 3+ events stay readable inside a compact widget footprint.
* **Three Indicator Styles:** Switch between **Title pills**, **Colored dots**, or **Event count badges** per day cell.
* **Full Hover Tooltips:** Hover over any event pill (or `+N` overflow badge) to see the full date, complete untruncated titles, time ranges, calendar names, locations, and description excerpts.

### 2. Sleek Collapsible Day Agenda
* **Zero Dead Space:** Defaults to a compact single-line summary bar at the bottom of the widget—click it (or the header toggle button) to expand the full scrollable day agenda.
* **Flexible Orientations:** Place the agenda **below** the month grid, **side-by-side**, or use **month grid only** mode.
* **Quick Merkuro Launch:** Jump straight into **Merkuro Calendar** from the widget header or double-click any day to add or edit events.

### 3. Native Plasma 6 Integration
* **Native "Add Widgets" Registration:** Appears directly under **Enter Edit Mode → Add Widgets → Date and Time** as **Merkuro Calendar**.
* **Theme & Panel Aware:** Binds all surfaces to `Kirigami.Theme` with configurable **Standard**, **Translucent**, or **Transparent** desktop backgrounds, plus a compact day-number + event-count badge fallback if placed in a panel.
* **Multi-Tab Settings Dialog:** Native **General**, **Appearance**, and **Calendars** tabs bound to `Plasmoid.configuration`.

---

## How It Syncs (Zero OAuth)

Instead of asking you to set up external API credentials, the widget reads from the exact same local **KDE Akonadi** store that **Merkuro Calendar** already syncs for you:

* **Tier 1 — Direct Akonadi Database:** Reads enabled event collections, Merkuro display names, hex colors, and RFC 5545 `VEVENT` / `RRULE` payloads directly from Akonadi's local database (`QMYSQL` / `QSQLITE`).
* **Tier 2 — `konsolekalendar` Fallback:** Uses `konsolekalendar` (if `akonadi-calendar-tools` is installed) when direct DB access is unavailable.
* **Tier 3 — Local `.ics` Fallback + `pimevents`:** Reads local KOrganizer / `akonadi_ical_resource` `.ics` files and merges with KDE Plasma's native `pimevents` plugin.

---

## Getting Started

### Prerequisites (Arch Linux)
* **KDE Plasma 6** (`plasma-workspace`)
* **Merkuro Calendar** (`merkuro`) with at least one calendar synced in Akonadi
* **KDE PIM Addons** (`kdepim-addons`)
* *(Optional)* `akonadi-calendar-tools` (fallback CLI support)

### Option A: Download `.plasmoid` (No Git Required)
1. Download the latest `io.github.malek1303.merkurocalendar-*.plasmoid` file from the [GitHub Releases](https://github.com/malek1303/deskcal-for-merkuro/releases) page.
2. Install it via KDE's UI (**Enter Edit Mode → Add Widgets… → Get New… → Install Widget from Local File…**) or from the terminal:
   ```bash
   kpackagetool6 --type Plasma/Applet --install io.github.malek1303.merkurocalendar-*.plasmoid
   ```

### Option B: Install from Source
1. Clone the repository:
   ```bash
   git clone https://github.com/malek1303/deskcal-for-merkuro.git
   cd deskcal-for-merkuro
   ```
2. Run the setup script—it checks dependencies, ensures Akonadi is running, installs the widget via `kpackagetool6`, and reloads Plasma Shell:
   ```bash
   ./setup.sh
   # or
   make install
   ```

> **Setup flags:**
> * `./setup.sh --no-deps` — Skip checking/installing packages with `pacman`.
> * `./setup.sh --no-restart` — Install without restarting `plasma-plasmashell.service`.
> * `./setup.sh --dev` (or `make dev`) — Symlink `package/` into `~/.local/share/plasma/plasmoids/` for live editing.

### Add to Your Desktop
1. Right-click anywhere on your KDE desktop and select **Enter Edit Mode**.
2. Click **Add Widgets…**.
3. Search for **Merkuro Calendar** and drag it onto your desktop (or into a panel).

### Customize
Right-click the widget → **Configure Merkuro Calendar…**:
* **General:** First day of week (`System Locale`, `Sunday`, or `Monday`), auto-refresh interval, ISO week numbers, and double-click action (`Open Merkuro Calendar` vs. `Expand day agenda details`).
* **Appearance:** Desktop background (`Standard`, `Translucent`, `Transparent`), layout orientation (`Below`, `Side-by-side`, `Grid only`), indicator style (`Title pills`, `Colored dots`, `Event count badge`), max events per cell, UI density scale, and agenda strip visibility.
* **Calendars:** Toggle individual Akonadi / Merkuro calendars on or off with live color indicators.

---

## Updating, Previewing & Uninstalling

### One-Command Update
Pulls the latest commits, runs the unit tests, upgrades the installed widget (while keeping your saved settings), and restarts Plasma Shell:
```bash
./update.sh
# or
make update
```

### Preview Standalone (Without Restarting Plasma)
```bash
make preview
# or
plasmawindowed io.github.malek1303.merkurocalendar
```

### Run Tests & QML Linter
```bash
make test
make lint
```

### Uninstall
```bash
./uninstall.sh
# or
make uninstall
```

---

## Repository Structure

```text
deskcal-for-merkuro/
├── CHANGELOG.md                             # Version history & release notes
├── LICENSE
├── Makefile                                 # install, dev, update, test, lint, preview, package, uninstall
├── README.md
├── setup.sh                                 # Dependency check, Akonadi start, install/--dev
├── update.sh                                # Git pull, unittest, kpackagetool6 --upgrade, reload
├── uninstall.sh                             # Clean removal & Plasma Shell reload
├── docs/
│   └── screenshots/                         # README widget screenshots
├── tests/
│   └── test_akonadi_bridge.py               # Unit tests for Akonadi DB, ICS/RRULE, and CLI fallbacks
└── package/
    ├── metadata.json                        # Plasma 6 Applet metadata (io.github.malek1303.merkurocalendar)
    └── contents/
        ├── config/
        │   ├── config.qml                   # Multi-tab settings model
        │   └── main.xml                     # KConfigXT schema for Plasmoid.configuration
        ├── scripts/
        │   └── akonadi_bridge.py            # Zero-dependency Python 3 Akonadi/ICS/RRULE bridge
        └── ui/
            ├── main.qml                     # Root PlasmoidItem & background hints
            ├── EventStore.qml               # Dual bridge (Akonadi bridge + Plasma pimevents)
            ├── FullRepresentation.qml       # Desktop layout + collapsible bottom summary bar
            ├── CompactRepresentation.qml    # Panel icon with today's date & event count badge
            ├── CalendarHeader.qml           # Navigation, agenda toggle, refresh, Open Merkuro
            ├── MonthGrid.qml                # Clipped 5/6-week responsive month grid
            ├── DayCell.qml                  # Adaptive 1/2-line event pills & hover tooltips
            ├── AgendaPane.qml               # Selected day's scrollable agenda & calendar badges
            ├── ConfigGeneral.qml            # General settings page
            ├── ConfigAppearance.qml         # Appearance settings page
            └── ConfigCalendars.qml          # Akonadi calendar filter page
```

---

## Troubleshooting

* **No events appear in the widget:**
  * Make sure Akonadi is running: `akonadictl status` (start it with `akonadictl start` if stopped).
  * Open **Merkuro Calendar** once and confirm your calendars are enabled and synced.
  * Test the bridge directly from the repo folder:
    ```bash
    python3 package/contents/scripts/akonadi_bridge.py --list-calendars
    ```
* **Widget still shows an older layout after upgrading:**
  * Run `./update.sh`, or remove and re-add **Merkuro Calendar** once on your desktop if Plasma cached older default dimensions.

---

## About the Author

Built and maintained by **Malek Mahdy**.

* **OS:** Arch Linux (I use Arch, btw)
* **GitHub:** [@malek1303](https://github.com/malek1303)
* **Contact:** [malekmahdy@ieee.org](mailto:malekmahdy@ieee.org)

Feel free to fork this repository or submit a pull request for whatever additions you want.

---

## License

Licensed under the [GPL-3.0-or-later](LICENSE). See [CHANGELOG.md](CHANGELOG.md) for release history.
