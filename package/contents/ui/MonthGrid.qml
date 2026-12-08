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
    id: monthGrid

    required property EventStore eventStore
    property bool showWeekNumbers: false
    property string eventIndicatorStyle: "pills"
    property int maxVisibleEvents: 3
    property real density: 1.0
    property string doubleClickAction: "openMerkuro"

    signal dayDoubleClicked(date clickedDate)

    readonly property int gridSpacing: Math.max(2, Math.round(Kirigami.Units.smallSpacing * 0.65 * density))
    readonly property int headerRowHeight: Math.max(15, Math.round(16 * density))
    readonly property int weekColumnWidth: Math.round(24 * density)

    readonly property int activeYear: eventStore.year > 0 ? eventStore.year : eventStore.todayDate.getFullYear()
    readonly property int activeMonth: eventStore.month > 0 ? eventStore.month : (eventStore.todayDate.getMonth() + 1)
    readonly property int firstDay: ((eventStore.resolvedFirstDayOfWeek % 7) + 7) % 7

    readonly property var gridModelData: buildGridModel(activeYear, activeMonth, firstDay)
    readonly property int weekCount: gridModelData.weekCount
    readonly property var gridCells: gridModelData.cells
    readonly property var weekNumbers: gridModelData.weeks

    clip: true

    function isoWeekNumber(dateObj) {
        const d = new Date(Date.UTC(dateObj.getFullYear(), dateObj.getMonth(), dateObj.getDate()));
        const dayNum = d.getUTCDay() || 7;
        d.setUTCDate(d.getUTCDate() + 4 - dayNum);
        const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
        return Math.ceil((((d - yearStart) / 86400000) + 1) / 7);
    }

    function buildGridModel(yr, mo, startWeekday) {
        const firstOfMonth = new Date(yr, mo - 1, 1, 12, 0, 0);
        const daysInMonth = new Date(yr, mo, 0, 12, 0, 0).getDate();
        const leadingEmptyDays = (firstOfMonth.getDay() - startWeekday + 7) % 7;
        const rowsNeeded = Math.max(5, Math.ceil((leadingEmptyDays + daysInMonth) / 7));
        const totalCells = rowsNeeded * 7;

        const cells = [];
        const weeks = [];
        const thursdayCol = (4 - startWeekday + 7) % 7;

        for (let i = 0; i < totalCells; ++i) {
            const d = new Date(yr, mo - 1, 1 - leadingEmptyDays + i, 12, 0, 0);
            const cellYear = d.getFullYear();
            const cellMonth = d.getMonth() + 1;
            const cellDay = d.getDate();
            cells.push({
                yearNumber: cellYear,
                monthNumber: cellMonth,
                dayNumber: cellDay,
                isCurrent: (cellYear === yr && cellMonth === mo)
            });
            if ((i % 7) === thursdayCol) {
                weeks.push(isoWeekNumber(d));
            }
        }

        return {
            weekCount: rowsNeeded,
            cells: cells,
            weeks: weeks
        };
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Math.max(2, monthGrid.gridSpacing)

        // Compact weekday header row (~16px height)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: monthGrid.headerRowHeight
            Layout.minimumHeight: monthGrid.headerRowHeight
            Layout.maximumHeight: monthGrid.headerRowHeight
            spacing: monthGrid.gridSpacing

            PlasmaComponents.Label {
                visible: monthGrid.showWeekNumbers
                Layout.preferredWidth: monthGrid.weekColumnWidth
                Layout.fillHeight: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: i18nc("Abbreviation for Week", "W")
                font.pixelSize: Math.max(9, Math.round(10.5 * monthGrid.density))
                font.bold: true
                color: Kirigami.Theme.disabledTextColor
            }

            Item {
                id: weekdayHeaders
                Layout.fillWidth: true
                Layout.fillHeight: true

                readonly property real colWidth: Math.max(1, (width - 6 * monthGrid.gridSpacing) / 7)

                Repeater {
                    model: 7

                    delegate: PlasmaComponents.Label {
                        required property int index
                        readonly property int weekdayIndex: (monthGrid.firstDay + index) % 7

                        x: Math.round(index * (weekdayHeaders.colWidth + monthGrid.gridSpacing))
                        y: 0
                        width: Math.round(weekdayHeaders.colWidth)
                        height: weekdayHeaders.height
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: Qt.locale().dayName(weekdayIndex, Locale.ShortFormat)
                        font.pixelSize: Math.max(9, Math.round(10.5 * monthGrid.density))
                        font.bold: true
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }
        }

        // Strictly clipped grid body: cellHeight * weekCount never exceeds gridBody.height
        Item {
            id: gridBody
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            readonly property int cellHeight: Math.max(
                1,
                Math.floor((height - (monthGrid.weekCount - 1) * monthGrid.gridSpacing) / monthGrid.weekCount)
            )

            Item {
                id: weekNumbersCol
                visible: monthGrid.showWeekNumbers
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: visible ? monthGrid.weekColumnWidth : 0
                clip: true

                Repeater {
                    model: monthGrid.showWeekNumbers ? monthGrid.weekNumbers : []

                    delegate: PlasmaComponents.Label {
                        id: weekNumLabel
                        required property int index
                        required property var modelData

                        x: 0
                        y: index * (gridBody.cellHeight + monthGrid.gridSpacing)
                        width: weekNumbersCol.width
                        height: gridBody.cellHeight
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: String(weekNumLabel.modelData)
                        font.pixelSize: Math.max(9, Math.round(10 * monthGrid.density))
                        font.italic: true
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }

            Item {
                id: gridArea
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.left: monthGrid.showWeekNumbers ? weekNumbersCol.right : parent.left
                anchors.leftMargin: monthGrid.showWeekNumbers ? monthGrid.gridSpacing : 0
                clip: true

                readonly property int cellWidth: Math.max(
                    1,
                    Math.floor((width - 6 * monthGrid.gridSpacing) / 7)
                )

                Repeater {
                    model: monthGrid.gridCells

                    delegate: DayCell {
                        id: dayCellDelegate
                        required property int index
                        required property var modelData

                        x: (index % 7) * (gridArea.cellWidth + monthGrid.gridSpacing)
                        y: Math.floor(index / 7) * (gridBody.cellHeight + monthGrid.gridSpacing)
                        width: gridArea.cellWidth
                        height: gridBody.cellHeight

                        eventStore: monthGrid.eventStore
                        dayNumber: dayCellDelegate.modelData.dayNumber
                        monthNumber: dayCellDelegate.modelData.monthNumber
                        yearNumber: dayCellDelegate.modelData.yearNumber
                        isCurrentMonth: dayCellDelegate.modelData.isCurrent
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
