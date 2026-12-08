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

    readonly property int headerRowHeight: Math.max(18, Math.round(20 * density))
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
        spacing: 2

        // Weekday header row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: monthGrid.headerRowHeight
            Layout.minimumHeight: monthGrid.headerRowHeight
            Layout.maximumHeight: monthGrid.headerRowHeight
            spacing: 4

            PlasmaComponents.Label {
                visible: monthGrid.showWeekNumbers
                Layout.preferredWidth: monthGrid.weekColumnWidth
                Layout.fillHeight: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: i18nc("Abbreviation for Week", "W").toUpperCase()
                font.pixelSize: Math.max(9.5, Math.round(10.5 * monthGrid.density))
                font.weight: Font.Medium
                opacity: 0.65
                color: Kirigami.Theme.textColor
            }

            Item {
                id: weekdayHeaders
                Layout.fillWidth: true
                Layout.fillHeight: true

                Repeater {
                    model: 7

                    delegate: PlasmaComponents.Label {
                        required property int index
                        readonly property int weekdayIndex: (monthGrid.firstDay + index) % 7

                        x: Math.round(index * weekdayHeaders.width / 7)
                        y: 0
                        width: Math.round((index + 1) * weekdayHeaders.width / 7) - x
                        height: weekdayHeaders.height
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: Qt.locale().dayName(weekdayIndex, Locale.ShortFormat).toUpperCase()
                        font.pixelSize: Math.max(9.5, Math.round(10.5 * monthGrid.density))
                        font.weight: Font.Medium
                        opacity: 0.65
                        color: Kirigami.Theme.textColor
                    }
                }
            }
        }

        // Unified rounded hairline calendar grid
        Item {
            id: gridBody
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Item {
                id: weekNumbersCol
                visible: monthGrid.showWeekNumbers
                anchors.top: parent.top
                anchors.topMargin: 1
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 1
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
                        y: Math.round(index * weekNumbersCol.height / monthGrid.weekCount)
                        width: weekNumbersCol.width
                        height: Math.round((index + 1) * weekNumbersCol.height / monthGrid.weekCount) - y
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: String(weekNumLabel.modelData)
                        font.pixelSize: Math.max(9, Math.round(10 * monthGrid.density))
                        font.italic: true
                        opacity: 0.65
                        color: Kirigami.Theme.textColor
                    }
                }
            }

            Rectangle {
                id: gridFrame
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.left: monthGrid.showWeekNumbers ? weekNumbersCol.right : parent.left
                anchors.leftMargin: monthGrid.showWeekNumbers ? 4 : 0
                radius: Kirigami.Units.cornerRadius
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
                clip: true

                Item {
                    id: gridArea
                    anchors.fill: parent
                    anchors.margins: 1
                    clip: true

                    Repeater {
                        model: monthGrid.gridCells

                        delegate: DayCell {
                            id: dayCellDelegate
                            required property int index
                            required property var modelData

                            readonly property int colIndex: index % 7
                            readonly property int rowIndex: Math.floor(index / 7)

                            x: Math.round(colIndex * gridArea.width / 7)
                            y: Math.round(rowIndex * gridArea.height / monthGrid.weekCount)
                            width: Math.round((colIndex + 1) * gridArea.width / 7) - x
                            height: Math.round((rowIndex + 1) * gridArea.height / monthGrid.weekCount) - y

                            showRightDivider: colIndex < 6
                            showBottomDivider: rowIndex < (monthGrid.weekCount - 1)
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
}
