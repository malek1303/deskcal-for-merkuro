/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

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
    property bool showAgendaPane: true

    property bool expandedAgendaDrawer: false

    signal toggleAgendaRequested()

    readonly property bool isSideLayout: layoutOrientation === "side"
    readonly property bool isGridOnly: layoutOrientation === "gridOnly"
    readonly property bool showAgenda: (!isGridOnly && showAgendaPane) || expandedAgendaDrawer

    implicitWidth: Math.round(Kirigami.Units.gridUnit * 34 * uiDensity)
    implicitHeight: Math.round(Kirigami.Units.gridUnit * 25 * uiDensity)

    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * (isSideLayout ? 30 : 24))
    Layout.minimumHeight: Math.round(Kirigami.Units.gridUnit * (showAgenda ? 20 : 16))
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
        anchors.margins: Math.round(Kirigami.Units.smallSpacing * fullRoot.uiDensity)
        spacing: Math.max(3, Math.round(Kirigami.Units.smallSpacing * 0.85 * fullRoot.uiDensity))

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
            rows: fullRoot.isSideLayout && fullRoot.showAgenda ? 1 : (fullRoot.showAgenda ? 3 : 1)
            columnSpacing: Math.round(Kirigami.Units.smallSpacing * 1.25 * fullRoot.uiDensity)
            rowSpacing: Math.max(3, Math.round(Kirigami.Units.smallSpacing * 0.75 * fullRoot.uiDensity))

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
                visible: fullRoot.showAgenda
                Layout.fillWidth: !fullRoot.isSideLayout
                Layout.fillHeight: fullRoot.isSideLayout
                Layout.preferredWidth: fullRoot.isSideLayout ? 1 : 0
                Layout.preferredHeight: fullRoot.isSideLayout ? 0 : 1
                color: Qt.alpha(Kirigami.Theme.textColor, 0.14)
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
                showCloseButton: fullRoot.isGridOnly && fullRoot.expandedAgendaDrawer

                onCloseRequested: fullRoot.expandedAgendaDrawer = false
            }
        }
    }
}
