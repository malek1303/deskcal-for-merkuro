/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support

KCM.SimpleKCM {
    id: configCalendars

    property var cfg_disabledCalendarIds: []

    property bool loading: false
    property bool bridgeAvailable: false
    property string bridgeReason: ""
    property string bridgeError: ""
    property var detectedCalendars: []

    readonly property string bridgeScriptPath: {
        const raw = Qt.resolvedUrl("../scripts/akonadi_bridge.py").toString();
        return raw.startsWith("file://") ? raw.slice(7) : raw;
    }

    function shellQuote(value) {
        return "'" + String(value).replace(/'/g, "'\\''") + "'";
    }

    function isCalendarEnabled(calendarId) {
        const list = cfg_disabledCalendarIds || [];
        return list.indexOf(String(calendarId)) === -1;
    }

    function setCalendarEnabled(calendarId, enabled) {
        const idStr = String(calendarId);
        const current = (cfg_disabledCalendarIds || []).map(x => String(x));
        const next = current.filter(x => x !== idStr);
        if (!enabled) {
            next.push(idStr);
        }
        cfg_disabledCalendarIds = next;
    }

    function refreshCalendars() {
        loading = true;
        bridgeError = "";
        const cmd = "python3 " + shellQuote(bridgeScriptPath) + " --list-calendars";
        calendarListSource.connectSource(cmd);
    }

    Component.onCompleted: refreshCalendars()

    Plasma5Support.DataSource {
        id: calendarListSource
        engine: "executable"
        connectedSources: []

        onNewData: (sourceName, data) => {
            configCalendars.loading = false;
            const stdout = data && data["stdout"] ? String(data["stdout"]).trim() : "";
            const stderr = data && data["stderr"] ? String(data["stderr"]).trim() : "";

            if (stdout.length > 0) {
                try {
                    const parsed = JSON.parse(stdout);
                    configCalendars.bridgeAvailable = Boolean(parsed.available);
                    configCalendars.bridgeReason = parsed.reason ? String(parsed.reason) : "";
                    configCalendars.bridgeError = parsed.error ? String(parsed.error) : "";
                    configCalendars.detectedCalendars = Array.isArray(parsed.calendars)
                        ? parsed.calendars
                        : [];
                } catch (e) {
                    configCalendars.bridgeError = "Failed to parse calendar list: " + e;
                }
            } else if (stderr.length > 0) {
                configCalendars.bridgeError = stderr;
            }

            calendarListSource.disconnectSource(sourceName);
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: i18n("Select which Akonadi / Merkuro calendars are displayed in the widget:")
            }

            PlasmaComponents.Button {
                icon.name: "view-refresh"
                text: i18n("Refresh")
                enabled: !configCalendars.loading
                onClicked: configCalendars.refreshCalendars()
            }
        }

        PlasmaComponents.BusyIndicator {
            Layout.alignment: Qt.AlignHCenter
            running: configCalendars.loading
            visible: configCalendars.loading
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: configCalendars.bridgeError.length > 0
            type: Kirigami.MessageType.Warning
            text: configCalendars.bridgeError
        }

        Kirigami.PlaceholderMessage {
            Layout.fillWidth: true
            visible: !configCalendars.loading && !configCalendars.bridgeAvailable
            icon.name: "view-calendar-list"
            text: i18n("Per-calendar filtering requires konsolekalendar")
            explanation: configCalendars.bridgeReason.length > 0
                ? configCalendars.bridgeReason
                : i18n("Install akonadi-calendar-tools to manage individual calendars. All Akonadi events still appear via KDE's native pimevents plugin.")
        }

        Kirigami.PlaceholderMessage {
            Layout.fillWidth: true
            visible: !configCalendars.loading && configCalendars.bridgeAvailable && configCalendars.detectedCalendars.length === 0
            icon.name: "view-calendar"
            text: i18n("No Akonadi calendars detected")
            explanation: i18n("Open Merkuro Calendar to configure or sync your calendar accounts, then click Refresh.")
        }

        ColumnLayout {
            visible: !configCalendars.loading && configCalendars.detectedCalendars.length > 0
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: configCalendars.detectedCalendars

                delegate: RowLayout {
                    id: calendarRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Rectangle {
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 12
                        radius: 6
                        color: (calendarRow.modelData && calendarRow.modelData.color)
                            ? calendarRow.modelData.color
                            : Kirigami.Theme.highlightColor
                    }

                    PlasmaComponents.CheckBox {
                        Layout.fillWidth: true
                        text: calendarRow.modelData
                            ? (calendarRow.modelData.name + " (ID: " + calendarRow.modelData.id + ")")
                            : ""
                        checked: calendarRow.modelData
                            ? configCalendars.isCalendarEnabled(calendarRow.modelData.id)
                            : true
                        onToggled: {
                            if (calendarRow.modelData) {
                                configCalendars.setCalendarEnabled(calendarRow.modelData.id, checked);
                            }
                        }
                    }
                }
            }
        }
    }
}
