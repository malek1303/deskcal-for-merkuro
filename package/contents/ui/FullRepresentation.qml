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

    property bool expandedAgendaDrawer: false

    readonly property bool isSideLayout: layoutOrientation === "side"
    readonly property bool isGridOnly: layoutOrientation === "gridOnly"
    readonly property bool showAgenda: !isGridOnly || expandedAgendaDrawer

    implicitWidth: Math.round(Kirigami.Units.gridUnit * 32 * uiDensity)
    implicitHeight: Math.round(Kirigami.Units.gridUnit * 28 * uiDensity)

    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * (isSideLayout ? 34 : 24))
    Layout.minimumHeight: Math.round(Kirigami.Units.gridUnit * (isGridOnly ? 18 : 24))
    Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * (isSideLayout ? 46 : 32) * uiDensity)
    Layout.preferredHeight: Math.round(Kirigami.Units.gridUnit * (isSideLayout ? 28 : 28) * uiDensity)

    // Subtle theme-aware translucent backdrop when user selects "translucent"
    Rectangle {
        anchors.fill: parent
        visible: fullRoot.backgroundStyle === "translucent"
        radius: Kirigami.Units.cornerRadius
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.35)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.round(Kirigami.Units.smallSpacing * 1.5 * fullRoot.uiDensity)
        spacing: Math.round(Kirigami.Units.smallSpacing * 1.25 * fullRoot.uiDensity)

        CalendarHeader {
            Layout.fillWidth: true
            eventStore: fullRoot.eventStore
            density: fullRoot.uiDensity
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: fullRoot.isSideLayout && fullRoot.showAgenda ? 2 : 1
            rows: fullRoot.isSideLayout && fullRoot.showAgenda ? 1 : (fullRoot.showAgenda ? 3 : 1)
            columnSpacing: Math.round(Kirigami.Units.largeSpacing * fullRoot.uiDensity)
            rowSpacing: Math.round(Kirigami.Units.smallSpacing * fullRoot.uiDensity)

            MonthGrid {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: fullRoot.isSideLayout ? 65 : 100
                Layout.preferredHeight: fullRoot.showAgenda && !fullRoot.isSideLayout ? 62 : 100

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
                visible: fullRoot.showAgenda && !fullRoot.isSideLayout
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            }

            AgendaPane {
                visible: fullRoot.showAgenda
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: fullRoot.isSideLayout ? 35 : 100
                Layout.preferredHeight: fullRoot.isSideLayout ? 100 : 38
                Layout.minimumHeight: Math.round(Kirigami.Units.gridUnit * 7)

                eventStore: fullRoot.eventStore
                density: fullRoot.uiDensity
                showCloseButton: fullRoot.isGridOnly && fullRoot.expandedAgendaDrawer

                onCloseRequested: fullRoot.expandedAgendaDrawer = false
            }
        }
    }
}

