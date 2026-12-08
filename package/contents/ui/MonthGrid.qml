/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

ColumnLayout {
    id: monthGrid

    required property EventStore eventStore
    property bool showWeekNumbers: false
    property string eventIndicatorStyle: "pills"
    property int maxVisibleEvents: 3
    property real density: 1.0
    property string doubleClickAction: "openMerkuro"

    signal dayDoubleClicked(date clickedDate)

    readonly property int gridSpacing: Math.max(2, Math.round(Kirigami.Units.smallSpacing * density))
    readonly property int weekColumnWidth: Math.round(28 * density)

    clip: true
    spacing: gridSpacing

    // Weekday header row
    RowLayout {
        Layout.fillWidth: true
        spacing: monthGrid.gridSpacing

        PlasmaComponents.Label {
            visible: monthGrid.showWeekNumbers
            Layout.preferredWidth: monthGrid.weekColumnWidth
            horizontalAlignment: Text.AlignHCenter
            text: i18nc("Abbreviation for Week", "W")
            font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * monthGrid.density)
            font.bold: true
            color: Kirigami.Theme.disabledTextColor
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: monthGrid.gridSpacing

            Repeater {
                model: 7

                delegate: PlasmaComponents.Label {
                    required property int index
                    readonly property int weekdayIndex: (monthGrid.eventStore.resolvedFirstDayOfWeek + index) % 7

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: Qt.locale().dayName(weekdayIndex, Locale.ShortFormat)
                    font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * monthGrid.density)
                    font.bold: true
                    color: Kirigami.Theme.disabledTextColor
                }
            }
        }
    }

    // Body: optional week numbers column + 7x6 day grid
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: monthGrid.gridSpacing

        ColumnLayout {
            visible: monthGrid.showWeekNumbers
            Layout.preferredWidth: monthGrid.weekColumnWidth
            Layout.fillHeight: true
            clip: true
            spacing: monthGrid.gridSpacing

            Repeater {
                model: monthGrid.showWeekNumbers ? monthGrid.eventStore.weeksModel : []

                delegate: Item {
                    id: weekItem
                    required property var modelData
                    implicitWidth: 0
                    implicitHeight: 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    PlasmaComponents.Label {
                        anchors.centerIn: parent
                        text: String(weekItem.modelData)
                        font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * monthGrid.density)
                        font.italic: true
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }
        }

        GridLayout {
            id: dayCellsGrid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            columns: 7
            rows: 6
            columnSpacing: monthGrid.gridSpacing
            rowSpacing: monthGrid.gridSpacing

            Repeater {
                model: monthGrid.eventStore.daysModel

                delegate: Item {
                    id: dayDelegateWrapper
                    required property int dayNumber
                    required property int monthNumber
                    required property int yearNumber
                    required property bool isCurrent

                    implicitWidth: 0
                    implicitHeight: 0
                    Layout.minimumWidth: 0
                    Layout.minimumHeight: 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 1
                    clip: true

                    DayCell {
                        anchors.fill: parent
                        eventStore: monthGrid.eventStore
                        dayNumber: dayDelegateWrapper.dayNumber
                        monthNumber: dayDelegateWrapper.monthNumber
                        yearNumber: dayDelegateWrapper.yearNumber
                        isCurrentMonth: dayDelegateWrapper.isCurrent
                        eventIndicatorStyle: monthGrid.eventIndicatorStyle
                        maxVisibleEvents: monthGrid.maxVisibleEvents
                        density: monthGrid.density
                        doubleClickAction: monthGrid.doubleClickAction

                        onDayDoubleClicked: clickedDate => monthGrid.dayDoubleClicked(clickedDate)
                    }
                }
            }
        }
    }
}
