/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.workspace.calendar as PlasmaCalendar

Item {
    id: store

    visible: false
    width: 0
    height: 0

    // Configuration inputs bound from main.qml
    property int firstDayOfWeekConfig: -1
    property int refreshIntervalMinutes: 15
    property var disabledCalendarIds: []

    // Calendar state
    property date todayDate: new Date()
    property date selectedDate: new Date()
    readonly property string selectedDateKey: formatDateKey(selectedDate)
    readonly property string todayDateKey: formatDateKey(todayDate)

    // Exposed backend properties
    readonly property alias calendarBackend: calendarBackend
    readonly property alias daysModel: calendarBackend.daysModel
    readonly property alias weeksModel: calendarBackend.weeksModel
    readonly property string monthName: calendarBackend.monthName
    readonly property int year: calendarBackend.year
    readonly property int month: calendarBackend.month
    readonly property int resolvedFirstDayOfWeek: firstDayOfWeekConfig < 0
        ? Qt.locale().firstDayOfWeek
        : firstDayOfWeekConfig

    // Bridge status & aggregated event maps
    property bool loading: false
    property bool bridgeAvailable: false
    property string bridgeReason: ""
    property string bridgeError: ""
    property var calendars: []
    property var pimEventsByDate: ({})
    property var bridgeEventsByDate: ({})
    property var eventsByDate: ({})
    property int revision: 0

    readonly property string bridgeScriptPath: {
        const raw = Qt.resolvedUrl("../scripts/akonadi_bridge.py").toString();
        return raw.startsWith("file://") ? raw.slice(7) : raw;
    }

    function shellQuote(value) {
        return "'" + String(value).replace(/'/g, "'\\''") + "'";
    }

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function formatDateKey(d) {
        if (!d || isNaN(d.getTime())) {
            return "";
        }
        return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate());
    }

    function normalizeDate(d) {
        return new Date(d.getFullYear(), d.getMonth(), d.getDate());
    }

    function selectDate(d) {
        if (!d || isNaN(d.getTime())) {
            return;
        }
        selectedDate = normalizeDate(d);
    }

    function goToPreviousMonth() {
        calendarBackend.previousMonth();
    }

    function goToNextMonth() {
        calendarBackend.nextMonth();
    }

    function goToToday() {
        todayDate = normalizeDate(new Date());
        calendarBackend.today = todayDate;
        calendarBackend.resetToToday();
        selectedDate = todayDate;
    }

    function refresh() {
        calendarBackend.updateData();
        pimRebuildTimer.restart();
        fetchBridgeEvents();
    }

    function openMerkuro() {
        launcherSource.connectSource("sh -c 'merkuro-calendar >/dev/null 2>&1 &'");
    }

    function eventsForDateKey(dateKey) {
        // Read revision to guarantee QML binding updates when eventsByDate is rebuilt
        const _rev = revision;
        if (_rev < 0 || !dateKey) {
            return [];
        }
        return eventsByDate[dateKey] || [];
    }

    function eventsForDate(d) {
        return eventsForDateKey(formatDateKey(d));
    }

    function formatTimeRange(ev) {
        if (!ev) {
            return "";
        }
        if (ev.isAllDay) {
            return i18n("All day");
        }
        const startDt = new Date(ev.start);
        const endDt = new Date(ev.end);
        if (isNaN(startDt.getTime())) {
            return "";
        }
        const loc = Qt.locale();
        const startStr = startDt.toLocaleTimeString(loc, Locale.ShortFormat);
        if (isNaN(endDt.getTime()) || endDt.getTime() === startDt.getTime()) {
            return startStr;
        }
        const endStr = endDt.toLocaleTimeString(loc, Locale.ShortFormat);
        return startStr + " – " + endStr;
    }

    function visibleGridRange() {
        const count = calendarBackend.daysModel.rowCount();
        let minDate = null;
        let maxDate = null;
        for (let i = 0; i < count; ++i) {
            const idx = calendarBackend.daysModel.index(i, 0);
            const yr = calendarBackend.daysModel.data(idx, Qt.UserRole + 1);
            const mo = calendarBackend.daysModel.data(idx, Qt.UserRole + 2);
            const dy = calendarBackend.daysModel.data(idx, Qt.UserRole + 3);
            if (yr && mo && dy) {
                const d = new Date(yr, mo - 1, dy);
                if (!minDate || d < minDate) {
                    minDate = d;
                }
                if (!maxDate || d > maxDate) {
                    maxDate = d;
                }
            }
        }
        if (!minDate || !maxDate) {
            const base = calendarBackend.displayedDate || todayDate;
            minDate = new Date(base.getFullYear(), base.getMonth(), 1);
            minDate.setDate(minDate.getDate() - 7);
            maxDate = new Date(base.getFullYear(), base.getMonth() + 1, 0);
            maxDate.setDate(maxDate.getDate() + 14);
        }
        return {
            start: formatDateKey(minDate),
            end: formatDateKey(maxDate)
        };
    }

    function rebuildPimEvents() {
        const map = {};
        const count = calendarBackend.daysModel.rowCount();
        const base = calendarBackend.displayedDate || todayDate;

        // Collect dates across the visible 42-day grid plus +/- 7 day buffer
        const seenDates = {};
        const datesToQuery = [];
        for (let i = 0; i < count; ++i) {
            const idx = calendarBackend.daysModel.index(i, 0);
            const yr = calendarBackend.daysModel.data(idx, Qt.UserRole + 1);
            const mo = calendarBackend.daysModel.data(idx, Qt.UserRole + 2);
            const dy = calendarBackend.daysModel.data(idx, Qt.UserRole + 3);
            if (yr && mo && dy) {
                const d = new Date(yr, mo - 1, dy);
                const k = formatDateKey(d);
                if (!seenDates[k]) {
                    seenDates[k] = true;
                    datesToQuery.push(d);
                }
            }
        }

        // Fallback if model role indices are not yet populated
        if (datesToQuery.length === 0) {
            const firstOfMonth = new Date(base.getFullYear(), base.getMonth(), 1);
            const startGrid = new Date(firstOfMonth);
            startGrid.setDate(firstOfMonth.getDate() - 7);
            for (let offset = 0; offset < 49; ++offset) {
                const d = new Date(startGrid);
                d.setDate(startGrid.getDate() + offset);
                const k = formatDateKey(d);
                if (!seenDates[k]) {
                    seenDates[k] = true;
                    datesToQuery.push(d);
                }
            }
        }

        for (let i = 0; i < datesToQuery.length; ++i) {
            const qDate = datesToQuery[i];
            const dateKey = formatDateKey(qDate);
            const rawEvents = calendarBackend.daysModel.eventsForDate(qDate) || [];
            if (rawEvents.length === 0) {
                continue;
            }
            const list = [];
            for (let j = 0; j < rawEvents.length; ++j) {
                const ev = rawEvents[j];
                if (!ev) {
                    continue;
                }
                const startDt = ev.startDateTime;
                const endDt = ev.endDateTime;
                const evColor = ev.eventColor ? String(ev.eventColor) : "";
                list.push({
                    uid: "",
                    title: ev.title || i18n("(Untitled event)"),
                    start: startDt ? startDt.toISOString() : (dateKey + "T00:00:00"),
                    end: endDt ? endDt.toISOString() : (dateKey + "T23:59:59"),
                    date: dateKey,
                    isAllDay: Boolean(ev.isAllDay),
                    isMinor: Boolean(ev.isMinor),
                    location: "",
                    description: ev.description || "",
                    calendarId: "",
                    calendarName: "",
                    color: evColor,
                    isRecurring: false,
                    source: "pimevents"
                });
            }
            if (list.length > 0) {
                map[dateKey] = list;
            }
        }

        pimEventsByDate = map;
        mergeAllEvents();
    }

    function mergeAllEvents() {
        const merged = {};
        const disabledSet = {};
        const disabledList = disabledCalendarIds || [];
        for (let i = 0; i < disabledList.length; ++i) {
            disabledSet[String(disabledList[i])] = true;
        }

        const allKeys = {};
        for (const k in pimEventsByDate) {
            allKeys[k] = true;
        }
        for (const k in bridgeEventsByDate) {
            allKeys[k] = true;
        }

        for (const dateKey in allKeys) {
            const combined = [];
            const seenSignature = {};

            // Prefer enriched Akonadi bridge events when available
            const bList = bridgeEventsByDate[dateKey] || [];
            for (let i = 0; i < bList.length; ++i) {
                const ev = bList[i];
                if (ev.calendarId && disabledSet[String(ev.calendarId)]) {
                    continue;
                }
                const sig = String(ev.title || "").trim().toLowerCase();
                seenSignature[sig] = true;
                combined.push(ev);
            }

            // Include native pimevents items (full events & colors even if konsolekalendar is absent,
            // or holidays/astronomical/extra items not already in bridge output)
            const pList = pimEventsByDate[dateKey] || [];
            for (let i = 0; i < pList.length; ++i) {
                const pev = pList[i];
                const sig = String(pev.title || "").trim().toLowerCase();
                if (bridgeAvailable && bList.length > 0 && seenSignature[sig]) {
                    continue;
                }
                if (bridgeAvailable && calendars.length > 0 && disabledList.length >= calendars.length) {
                    // User explicitly unchecked every Akonadi calendar
                    continue;
                }
                combined.push(pev);
            }

            if (combined.length > 0) {
                combined.sort((a, b) => {
                    if (a.isAllDay !== b.isAllDay) {
                        return a.isAllDay ? -1 : 1;
                    }
                    if (a.start !== b.start) {
                        return a.start < b.start ? -1 : 1;
                    }
                    return String(a.title).localeCompare(String(b.title));
                });
                merged[dateKey] = combined;
            }
        }

        eventsByDate = merged;
        revision = revision + 1;
    }

    function fetchBridgeEvents() {
        const base = calendarBackend.displayedDate || todayDate;
        const rangeStart = new Date(base.getFullYear(), base.getMonth(), 1);
        rangeStart.setDate(rangeStart.getDate() - 7);
        const rangeEnd = new Date(base.getFullYear(), base.getMonth() + 1, 0);
        rangeEnd.setDate(rangeEnd.getDate() + 14);

        const startStr = formatDateKey(rangeStart);
        const endStr = formatDateKey(rangeEnd);

        const cmd = "python3 " + shellQuote(bridgeScriptPath)
            + " --events --start " + shellQuote(startStr)
            + " --end " + shellQuote(endStr);

        loading = true;
        bridgeSource.connectSource(cmd);
    }

    onDisabledCalendarIdsChanged: mergeAllEvents()
    onResolvedFirstDayOfWeekChanged: {
        pimRebuildTimer.restart();
    }

    PlasmaCalendar.EventPluginsManager {
        id: pluginsManager
        Component.onCompleted: {
            populateEnabledPluginsList(["pimevents"]);
        }
    }

    PlasmaCalendar.Calendar {
        id: calendarBackend
        days: 7
        weeks: 6
        firstDayOfWeek: store.resolvedFirstDayOfWeek
        today: store.todayDate

        Component.onCompleted: {
            daysModel.setPluginsManager(pluginsManager);
            pimRebuildTimer.restart();
            store.fetchBridgeEvents();
        }

        onDisplayedDateChanged: {
            pimRebuildTimer.restart();
            store.fetchBridgeEvents();
        }
    }

    Connections {
        target: calendarBackend.daysModel
        function onAgendaUpdated() {
            pimRebuildTimer.restart();
        }
        function onModelReset() {
            pimRebuildTimer.restart();
        }
        function onDataChanged() {
            pimRebuildTimer.restart();
        }
    }

    Timer {
        id: pimRebuildTimer
        interval: 40
        repeat: false
        onTriggered: store.rebuildPimEvents()
    }

    Timer {
        id: autoRefreshTimer
        interval: Math.max(1, store.refreshIntervalMinutes) * 60000
        running: store.refreshIntervalMinutes > 0
        repeat: true
        onTriggered: store.refresh()
    }

    Timer {
        id: dayRolloverTimer
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            const now = store.normalizeDate(new Date());
            if (store.formatDateKey(now) !== store.todayDateKey) {
                store.todayDate = now;
                calendarBackend.today = now;
                store.refresh();
            }
        }
    }

    Plasma5Support.DataSource {
        id: bridgeSource
        engine: "executable"
        connectedSources: []

        onNewData: (sourceName, data) => {
            store.loading = false;
            const stdout = data && data["stdout"] ? String(data["stdout"]).trim() : "";
            const stderr = data && data["stderr"] ? String(data["stderr"]).trim() : "";

            if (stdout.length > 0) {
                try {
                    const parsed = JSON.parse(stdout);
                    store.bridgeAvailable = Boolean(parsed.available);
                    store.bridgeReason = parsed.reason ? String(parsed.reason) : "";
                    store.bridgeError = parsed.error ? String(parsed.error) : "";
                    store.calendars = Array.isArray(parsed.calendars) ? parsed.calendars : [];

                    const grouped = {};
                    const evList = Array.isArray(parsed.events) ? parsed.events : [];
                    for (let i = 0; i < evList.length; ++i) {
                        const ev = evList[i];
                        if (!ev || !ev.date) {
                            continue;
                        }
                        if (!grouped[ev.date]) {
                            grouped[ev.date] = [];
                        }
                        grouped[ev.date].push({
                            uid: ev.uid || "",
                            title: ev.title || i18n("(Untitled event)"),
                            start: ev.start || "",
                            end: ev.end || "",
                            date: ev.date,
                            isAllDay: Boolean(ev.isAllDay),
                            isMinor: false,
                            location: ev.location || "",
                            description: ev.description || "",
                            calendarId: ev.calendarId || "",
                            calendarName: ev.calendarName || "",
                            color: ev.color || "",
                            isRecurring: Boolean(ev.isRecurring),
                            source: "akonadi_bridge"
                        });
                    }
                    store.bridgeEventsByDate = grouped;
                    store.mergeAllEvents();
                } catch (e) {
                    store.bridgeError = "Failed to parse bridge JSON: " + e;
                }
            } else if (stderr.length > 0) {
                store.bridgeError = stderr;
            }

            // Always disconnect so subsequent manual or timer refreshes re-execute the script
            bridgeSource.disconnectSource(sourceName);
        }
    }

    Plasma5Support.DataSource {
        id: launcherSource
        engine: "executable"
        connectedSources: []

        onNewData: (sourceName, data) => {
            launcherSource.disconnectSource(sourceName);
        }
    }
}
