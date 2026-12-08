/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Rectangle {
    id: cell

    required property EventStore eventStore
    required property int dayNumber
    required property int monthNumber
    required property int yearNumber
    required property bool isCurrentMonth

    property string eventIndicatorStyle: "pills"
    property int maxVisibleEvents: 3
    property real density: 1.0
    property string doubleClickAction: "openMerkuro"

    signal dayClicked(date clickedDate)
    signal dayDoubleClicked(date clickedDate)

    readonly property date cellDate: new Date(yearNumber, monthNumber - 1, dayNumber, 12, 0, 0)
    readonly property string dateKey: eventStore.formatYmd(yearNumber, monthNumber, dayNumber)
    readonly property bool isToday: dateKey === eventStore.todayDateKey
    readonly property bool isSelected: dateKey === eventStore.selectedDateKey
    readonly property var dayEvents: eventStore.eventsForDateKey(dateKey)
    readonly property int eventCount: dayEvents.length

    // Compact 14px top header + slim 11.5px event pills -> 3 pills fit inside ~54px cell
    readonly property int topRowHeight: Math.max(13, Math.round(14 * density))
    readonly property int pillHeight: Math.max(11, Math.round(11.5 * density))
    readonly property int pillSpacing: 1
    readonly property int availablePillHeight: Math.max(0, height - topRowHeight - 5)
    readonly property int maxByHeight: Math.max(0, Math.floor((availablePillHeight + pillSpacing) / (pillHeight + pillSpacing)))

    readonly property int visiblePillCount: eventIndicatorStyle === "pills"
        ? Math.min(eventCount, Math.max(1, maxVisibleEvents), maxByHeight)
        : 0
    readonly property int visibleDotCount: eventIndicatorStyle === "dots"
        ? Math.min(eventCount, Math.max(1, maxVisibleEvents))
        : 0
    readonly property int overflowCount: {
        if (eventIndicatorStyle === "pills") {
            return Math.max(0, eventCount - visiblePillCount);
        }
        if (eventIndicatorStyle === "dots") {
            return Math.max(0, eventCount - visibleDotCount);
        }
        return 0;
    }

    clip: true
    radius: Math.max(3, Math.round(Kirigami.Units.cornerRadius * 0.75 * density))
    color: {
        if (isSelected) {
            return Qt.alpha(Kirigami.Theme.highlightColor, 0.18);
        }
        if (mouseArea.containsMouse) {
            return Qt.alpha(Kirigami.Theme.highlightColor, 0.09);
        }
        if (isCurrentMonth && eventCount > 0) {
            return Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.45);
        }
        if (isCurrentMonth) {
            return Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.16);
        }
        return "transparent";
    }

    border.width: (isToday || isSelected) ? 1.5 : ((mouseArea.containsMouse || eventCount > 0) ? 1 : 0)
    border.color: {
        if (isToday) {
            return Kirigami.Theme.highlightColor;
        }
        if (isSelected) {
            return Qt.alpha(Kirigami.Theme.highlightColor, 0.65);
        }
        if (mouseArea.containsMouse) {
            return Qt.alpha(Kirigami.Theme.textColor, 0.22);
        }
        return Qt.alpha(Kirigami.Theme.textColor, isCurrentMonth ? 0.12 : 0.05);
    }

    opacity: isCurrentMonth ? 1.0 : 0.50

    function eventColorFor(ev) {
        if (ev && ev.color && String(ev.color).length > 0) {
            return ev.color;
        }
        return Kirigami.Theme.highlightColor;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 3
        anchors.rightMargin: 3
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        spacing: 1

        // 1. Compact 14px Top Header Row: day number (left) + count/+N overflow (right)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: cell.topRowHeight
            Layout.minimumHeight: cell.topRowHeight
            Layout.maximumHeight: cell.topRowHeight
            spacing: 2

            Rectangle {
                id: dayBadge
                Layout.preferredWidth: Math.max(dayLabel.implicitWidth + 6, cell.topRowHeight)
                Layout.preferredHeight: cell.topRowHeight
                radius: height / 2
                color: cell.isToday ? Kirigami.Theme.highlightColor : "transparent"

                PlasmaComponents.Label {
                    id: dayLabel
                    anchors.centerIn: parent
                    text: String(cell.dayNumber)
                    font.pixelSize: Math.max(9, Math.round(10.5 * cell.density))
                    font.bold: cell.isToday || cell.isSelected
                    color: {
                        if (cell.isToday) {
                            return Kirigami.Theme.highlightedTextColor;
                        }
                        return cell.isCurrentMonth ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor;
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }

            // Explicit "badge" mode
            Rectangle {
                visible: cell.eventIndicatorStyle === "badge" && cell.eventCount > 0
                Layout.preferredWidth: Math.max(badgeCountLabel.implicitWidth + 6, cell.topRowHeight)
                Layout.preferredHeight: cell.topRowHeight
                radius: height / 2
                color: Kirigami.Theme.highlightColor

                PlasmaComponents.Label {
                    id: badgeCountLabel
                    anchors.centerIn: parent
                    text: String(cell.eventCount)
                    font.pixelSize: Math.max(8, Math.round(9 * cell.density))
                    font.bold: true
                    color: Kirigami.Theme.highlightedTextColor
                }
            }

            // Subtle +N overflow label on the same 14px top line
            PlasmaComponents.Label {
                visible: cell.overflowCount > 0 && cell.eventIndicatorStyle !== "badge"
                text: "+" + cell.overflowCount
                font.pixelSize: Math.max(8, Math.round(9 * cell.density))
                font.bold: true
                color: Kirigami.Theme.disabledTextColor
            }
        }

        // 2. Clipped Event Pills / Dots Area
        Item {
            id: eventsArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            visible: cell.eventCount > 0 && cell.eventIndicatorStyle !== "badge"

            // Slim 11-12px event pills
            Column {
                id: pillsColumn
                visible: cell.eventIndicatorStyle === "pills" && cell.visiblePillCount > 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: cell.pillSpacing

                Repeater {
                    model: cell.visiblePillCount

                    delegate: Rectangle {
                        id: pillDelegate
                        required property int index
                        readonly property var ev: cell.dayEvents[index]

                        width: pillsColumn.width
                        height: cell.pillHeight
                        clip: true
                        radius: 2
                        color: Qt.alpha(cell.eventColorFor(pillDelegate.ev), 0.22)

                        Rectangle {
                            id: colorBar
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 2
                            radius: 1
                            color: cell.eventColorFor(pillDelegate.ev)
                        }

                        PlasmaComponents.Label {
                            anchors.left: colorBar.right
                            anchors.leftMargin: 3
                            anchors.right: parent.right
                            anchors.rightMargin: 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: pillDelegate.ev ? pillDelegate.ev.title : ""
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            font.pixelSize: Math.max(8.5, Math.round(9.5 * cell.density))
                            color: Kirigami.Theme.textColor
                        }
                    }
                }
            }

            // "dots" indicator style
            Flow {
                visible: cell.eventIndicatorStyle === "dots" && cell.visibleDotCount > 0
                anchors.fill: parent
                spacing: 2

                Repeater {
                    model: cell.visibleDotCount

                    delegate: Rectangle {
                        id: dotDelegate
                        required property int index
                        readonly property var ev: cell.dayEvents[index]

                        width: Math.max(5, Math.round(6 * cell.density))
                        height: width
                        radius: width / 2
                        color: cell.eventColorFor(dotDelegate.ev)
                    }
                }
            }
        }

        // Keep top row pinned at top when day has no visible event area
        Item {
            visible: !eventsArea.visible
            Layout.fillHeight: true
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton

        onClicked: {
            cell.eventStore.selectDate(cell.cellDate);
            cell.dayClicked(cell.cellDate);
        }

        onDoubleClicked: {
            cell.eventStore.selectDate(cell.cellDate);
            cell.dayDoubleClicked(cell.cellDate);
            if (cell.doubleClickAction === "openMerkuro") {
                cell.eventStore.openMerkuro();
            }
        }
    }
}
