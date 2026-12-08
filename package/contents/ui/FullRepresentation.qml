/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: fullRoot

    required property EventStore eventStore
    property string backgroundStyle: "standard"
    property string layoutOrientation: "below"
    property string eventIndicatorStyle: "pills"
    property int maxVisibleEvents: 3
    property real uiDensity: 1.0
    property bool showWeekNumbers: false
    property string doubleClickAction: "openMerkuro"
    property bool showAgendaPane: false

    property bool expandedAgendaDrawer: false

    signal toggleAgendaRequested()

    readonly property bool isSideLayout: layoutOrientation === "side"
    readonly property bool isGridOnly: layoutOrientation === "gridOnly"
    readonly property bool showAgenda: (!isGridOnly && showAgendaPane) || expandedAgendaDrawer
    readonly property bool showCollapsedStrip: !isSideLayout && !isGridOnly && !showAgenda
    readonly property var selectedDayEvents: eventStore.eventsForDateKey(eventStore.selectedDateKey)

    implicitWidth: Math.round(580 * uiDensity)
    implicitHeight: Math.round(430 * uiDensity)

    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * (isSideLayout ? 30 : 24))
    Layout.minimumHeight: 380
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    // Subtle theme-aware translucent backdrop when user selects "translucent"
    Rectangle {
        anchors.fill: parent
        visible: fullRoot.backgroundStyle === "translucent"
        radius: Kirigami.Units.cornerRadius
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.35)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        spacing: 3

        CalendarHeader {
            Layout.fillWidth: true
            eventStore: fullRoot.eventStore
            density: fullRoot.uiDensity
            agendaVisible: fullRoot.showAgenda
            onToggleAgendaRequested: fullRoot.toggleAgendaRequested()
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: fullRoot.isSideLayout && fullRoot.showAgenda ? 3 : 1
            rows: fullRoot.isSideLayout && fullRoot.showAgenda ? 1 : 4
            columnSpacing: Math.round(Kirigami.Units.smallSpacing * 1.25 * fullRoot.uiDensity)
            rowSpacing: Math.max(2, Math.round(Kirigami.Units.smallSpacing * 0.6 * fullRoot.uiDensity))

            MonthGrid {
                z: 1
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: fullRoot.isSideLayout && fullRoot.showAgenda ? 720 : -1
                Layout.preferredHeight: -1

                eventStore: fullRoot.eventStore
                showWeekNumbers: fullRoot.showWeekNumbers
                eventIndicatorStyle: fullRoot.eventIndicatorStyle
                maxVisibleEvents: fullRoot.maxVisibleEvents
                density: fullRoot.uiDensity
                doubleClickAction: fullRoot.doubleClickAction

                onDayDoubleClicked: {
                    if (fullRoot.doubleClickAction === "expandDay") {
                        fullRoot.expandedAgendaDrawer = true;
                    }
                }
            }

            Rectangle {
                z: 2
                visible: fullRoot.showAgenda || fullRoot.showCollapsedStrip
                Layout.fillWidth: !fullRoot.isSideLayout
                Layout.fillHeight: fullRoot.isSideLayout
                Layout.preferredWidth: fullRoot.isSideLayout ? 1 : 0
                Layout.preferredHeight: fullRoot.isSideLayout ? 0 : 1
                color: Qt.alpha(Kirigami.Theme.textColor, 0.1)
            }

            // Sleek single-line collapsed selected-day bar (click to expand full agenda)
            Rectangle {
                id: collapsedStrip
                z: 2
                visible: fullRoot.showCollapsedStrip
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(24 * fullRoot.uiDensity)
                Layout.minimumHeight: Math.round(24 * fullRoot.uiDensity)
                Layout.maximumHeight: Math.round(24 * fullRoot.uiDensity)
                radius: Kirigami.Units.cornerRadius
                border.width: 1
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
                color: stripMouse.containsMouse
                    ? Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.95)
                    : Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.45)

                Behavior on color {
                    ColorAnimation {
                        duration: Kirigami.Units.shortDuration
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    spacing: 6

                    PlasmaComponents.Label {
                        text: fullRoot.eventStore.selectedDate.toLocaleDateString(Qt.locale(), Locale.ShortFormat)
                        font.bold: true
                        font.pixelSize: Math.max(9.5, Math.round(Kirigami.Theme.smallFont.pixelSize * fullRoot.uiDensity))
                        color: Kirigami.Theme.textColor
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 12
                        color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
                    }

                    Rectangle {
                        visible: fullRoot.selectedDayEvents.length > 0
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: (fullRoot.selectedDayEvents.length > 0 && fullRoot.selectedDayEvents[0].color)
                            ? fullRoot.selectedDayEvents[0].color
                            : Kirigami.Theme.highlightColor
                    }

                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Math.max(9.5, Math.round(Kirigami.Theme.smallFont.pixelSize * fullRoot.uiDensity))
                        color: fullRoot.selectedDayEvents.length > 0
                            ? Kirigami.Theme.textColor
                            : Kirigami.Theme.disabledTextColor
                        text: {
                            if (fullRoot.selectedDayEvents.length === 0) {
                                return i18n("No events scheduled");
                            }
                            const firstEv = fullRoot.selectedDayEvents[0];
                            const timeText = fullRoot.eventStore.formatTimeRange(firstEv);
                            return (timeText ? (timeText + " · ") : "") + firstEv.title;
                        }
                    }

                    Rectangle {
                        visible: fullRoot.selectedDayEvents.length > 0
                        Layout.preferredWidth: stripCountLabel.implicitWidth + 8
                        Layout.preferredHeight: 15
                        radius: 7.5
                        color: Qt.alpha(Kirigami.Theme.highlightColor, 0.2)

                        PlasmaComponents.Label {
                            id: stripCountLabel
                            anchors.centerIn: parent
                            text: String(fullRoot.selectedDayEvents.length)
                            font.pixelSize: Math.max(8.5, Math.round(9.5 * fullRoot.uiDensity))
                            font.bold: true
                            color: Kirigami.Theme.textColor
                        }
                    }

                    Kirigami.Icon {
                        source: "go-up"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.8
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small * 0.8
                        opacity: 0.75
                    }
                }

                MouseArea {
                    id: stripMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: fullRoot.toggleAgendaRequested()
                }
            }

            AgendaPane {
                id: agendaPane
                z: 2
                visible: fullRoot.showAgenda
                compactBottomStrip: !fullRoot.isSideLayout

                Layout.fillWidth: true
                Layout.fillHeight: fullRoot.isSideLayout
                Layout.preferredWidth: fullRoot.isSideLayout ? 280 : -1
                Layout.minimumWidth: fullRoot.isSideLayout ? Math.round(Kirigami.Units.gridUnit * 12) : 0
                Layout.preferredHeight: fullRoot.isSideLayout
                    ? -1
                    : Math.min(agendaPane.desiredHeight, Math.round(Kirigami.Units.gridUnit * 5.5 * fullRoot.uiDensity))
                Layout.maximumHeight: fullRoot.isSideLayout
                    ? 100000
                    : Math.round(Kirigami.Units.gridUnit * 5.5 * fullRoot.uiDensity)

                eventStore: fullRoot.eventStore
                density: fullRoot.uiDensity
                showCloseButton: !fullRoot.isSideLayout

                onCloseRequested: {
                    if (fullRoot.expandedAgendaDrawer) {
                        fullRoot.expandedAgendaDrawer = false;
                    }
                    if (fullRoot.showAgendaPane) {
                        fullRoot.toggleAgendaRequested();
                    }
                }
            }
        }
    }
}
