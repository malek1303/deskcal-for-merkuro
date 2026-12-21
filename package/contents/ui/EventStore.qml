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

    // Calendar state (anchored at local noon to avoid midnight DST shifts)
    property date todayDate: normalizeDate(new Date())
    property date selectedDate: normalizeDate(new Date())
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
    property string bridgeBackend: ""
    property bool akonadiPending: false
    property bool akonadiStartRequested: false
    property bool initialDbSyncDone: false
    property int startupRetryAttempt: 0
    readonly property var startupRetryDelaysMs: [2000, 3000, 5000, 8000, 12000, 15000, 20000, 30000]
    property string activeBridgeSource: ""
    property bool pendingBridgeRefetch: false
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

    function formatYmd(y, m, d) {
        return y + "-" + pad2(m) + "-" + pad2(d);
    }

    function formatDateKey(d) {
        if (!d || isNaN(d.getTime())) {
            return "";
        }
        return formatYmd(d.getFullYear(), d.getMonth() + 1, d.getDate());
    }

    function normalizeDate(d) {
        return new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12, 0, 0);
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
        startupRetryAttempt = 0;
        akonadiStartRequested = false;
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

    function visibleMonthBaseDate() {
        if (calendarBackend.year > 0 && calendarBackend.month > 0) {
            return new Date(calendarBackend.year, calendarBackend.month - 1, 1);
        }
        const base = calendarBackend.displayedDate || todayDate;
        return new Date(base.getFullYear(), base.getMonth(), 1);
    }

    function visibleGridRange() {
        const firstOfMonth = visibleMonthBaseDate();
        const minDate = new Date(firstOfMonth);
        minDate.setDate(firstOfMonth.getDate() - 7);
        const maxDate = new Date(minDate);
        maxDate.setDate(minDate.getDate() + 55);
        return {
            startDate: minDate,
            endDate: maxDate,
            start: formatDateKey(minDate),
            end: formatDateKey(maxDate)
        };
    }

    function rebuildPimEvents() {
        const map = {};
        const range = visibleGridRange();
        const datesToQuery = [];
        for (let offset = 0; offset < 56; ++offset) {
            const d = new Date(range.startDate);
            d.setDate(range.startDate.getDate() + offset);
            datesToQuery.push(d);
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
        bridgeDebounceTimer.restart();
    }

    function executeBridgeFetch() {
        if (activeBridgeSource.length > 0) {
            pendingBridgeRefetch = true;
            return;
        }
        const range = visibleGridRange();
        let cmd = "python3 " + shellQuote(bridgeScriptPath)
            + " --events --start " + shellQuote(range.start)
            + " --end " + shellQuote(range.end);

        if ((!initialDbSyncDone || akonadiPending) && !akonadiStartRequested) {
            cmd += " --ensure-akonadi";
            akonadiStartRequested = true;
        }

        activeBridgeSource = cmd;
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
        id: bridgeDebounceTimer
        interval: 80
        repeat: false
        onTriggered: store.executeBridgeFetch()
    }

    Timer {
        id: startupRetryTimer
        interval: 2000
        repeat: false
        onTriggered: store.fetchBridgeEvents()
    }

    Timer {
        id: postBootSyncTimer
        interval: 30000
        repeat: false
        onTriggered: store.fetchBridgeEvents()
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
            store.activeBridgeSource = "";
            store.loading = false;
            const stdout = data && data["stdout"] ? String(data["stdout"]).trim() : "";
            const stderr = data && data["stderr"] ? String(data["stderr"]).trim() : "";
            let shouldRetry = false;

            if (stdout.length > 0) {
                try {
                    const parsed = JSON.parse(stdout);
                    store.bridgeAvailable = Boolean(parsed.available);
                    store.bridgeBackend = parsed.backend ? String(parsed.backend) : "";
                    store.akonadiPending = Boolean(parsed.akonadiPending);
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

                    // Do not wipe already-loaded events with an empty fallback while Akonadi starts up
                    if (!store.akonadiPending || evList.length > 0 || Object.keys(store.bridgeEventsByDate).length === 0) {
                        store.bridgeEventsByDate = grouped;
                        store.mergeAllEvents();
                    }

                    if (store.akonadiPending || !store.bridgeAvailable) {
                        shouldRetry = true;
                    } else {
                        startupRetryTimer.stop();
                        store.startupRetryAttempt = 0;
                        if (!store.initialDbSyncDone) {
                            store.initialDbSyncDone = true;
                            postBootSyncTimer.restart();
                        }
                    }
                } catch (e) {
                    store.bridgeError = "Failed to parse bridge JSON: " + e;
                    shouldRetry = true;
                }
            } else {
                if (stderr.length > 0) {
                    store.bridgeError = stderr;
                }
                shouldRetry = true;
            }

            // Always disconnect so subsequent manual or timer refreshes re-execute the script
            bridgeSource.disconnectSource(sourceName);

            if (store.pendingBridgeRefetch) {
                store.pendingBridgeRefetch = false;
                bridgeDebounceTimer.restart();
            } else if (shouldRetry && store.startupRetryAttempt < store.startupRetryDelaysMs.length) {
                startupRetryTimer.interval = store.startupRetryDelaysMs[store.startupRetryAttempt];
                store.startupRetryAttempt = store.startupRetryAttempt + 1;
                startupRetryTimer.restart();
            }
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
