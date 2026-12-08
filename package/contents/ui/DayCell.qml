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

    readonly property int topRowHeight: Math.max(18, Math.round(22 * density))
    readonly property int pillHeight: Math.max(14, Math.round(Kirigami.Units.gridUnit * 1.05 * density))
    readonly property int pillSpacing: 2
    readonly property int maxByHeight: eventsArea.height < pillHeight
        ? 0
        : Math.max(1, Math.floor((eventsArea.height + pillSpacing) / (pillHeight + pillSpacing)))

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
    radius: Math.round(Kirigami.Units.cornerRadius * density)
    color: {
        if (isSelected) {
            return Qt.alpha(Kirigami.Theme.highlightColor, 0.16);
        }
        if (mouseArea.containsMouse) {
            return Qt.alpha(Kirigami.Theme.highlightColor, 0.08);
        }
        if (isCurrentMonth && eventCount > 0) {
            return Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.45);
        }
        if (isCurrentMonth) {
            return Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.14);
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

    opacity: isCurrentMonth ? 1.0 : 0.52

    function eventColorFor(ev) {
        if (ev && ev.color && String(ev.color).length > 0) {
            return ev.color;
        }
        return Kirigami.Theme.highlightColor;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 2

        // 1. Fixed-height Top Row: Day number badge (left) + optional count/overflow badge (right)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: cell.topRowHeight
            Layout.minimumHeight: cell.topRowHeight
            Layout.maximumHeight: cell.topRowHeight
            spacing: 2

            Rectangle {
                id: dayBadge
                Layout.preferredWidth: Math.max(dayLabel.implicitWidth + 8, cell.topRowHeight)
                Layout.preferredHeight: cell.topRowHeight
                radius: height / 2
                color: cell.isToday ? Kirigami.Theme.highlightColor : "transparent"

                PlasmaComponents.Label {
                    id: dayLabel
                    anchors.centerIn: parent
                    text: String(cell.dayNumber)
                    font.pixelSize: Math.round(Kirigami.Theme.defaultFont.pixelSize * Math.min(1.1, 0.9 * cell.density))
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

            // Event count badge ("badge" mode)
            Rectangle {
                visible: cell.eventIndicatorStyle === "badge" && cell.eventCount > 0
                Layout.preferredWidth: Math.max(badgeCountLabel.implicitWidth + 8, 18)
                Layout.preferredHeight: Math.min(cell.topRowHeight - 2, 18)
                radius: height / 2
                color: Kirigami.Theme.highlightColor

                PlasmaComponents.Label {
                    id: badgeCountLabel
                    anchors.centerIn: parent
                    text: String(cell.eventCount)
                    font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.9)
                    font.bold: true
                    color: Kirigami.Theme.highlightedTextColor
                }
            }

            // "+N" / "+N more" overflow badge in top row
            Rectangle {
                visible: cell.overflowCount > 0 && cell.eventIndicatorStyle !== "badge"
                Layout.preferredWidth: overflowLabel.implicitWidth + 8
                Layout.preferredHeight: Math.min(cell.topRowHeight - 2, 17)
                radius: height / 2
                color: Qt.alpha(Kirigami.Theme.textColor, 0.12)

                PlasmaComponents.Label {
                    id: overflowLabel
                    anchors.centerIn: parent
                    text: cell.width > 105
                        ? i18n("+%1 more", cell.overflowCount)
                        : ("+" + cell.overflowCount)
                    font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.85)
                    color: Kirigami.Theme.textColor
                }
            }
        }

        // 2. Clipped Bottom Area: Event pills or dots
        Item {
            id: eventsArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            visible: cell.eventCount > 0 && cell.eventIndicatorStyle !== "badge"

            // "pills" indicator style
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
                        radius: Math.round(3 * cell.density)
                        color: Qt.alpha(cell.eventColorFor(pillDelegate.ev), 0.2)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 2
                            anchors.rightMargin: 3
                            spacing: 3

                            Rectangle {
                                Layout.preferredWidth: 3
                                Layout.fillHeight: true
                                Layout.topMargin: 2
                                Layout.bottomMargin: 2
                                radius: 1.5
                                color: cell.eventColorFor(pillDelegate.ev)
                            }

                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: pillDelegate.ev ? pillDelegate.ev.title : ""
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * Math.min(1.0, 0.9 * cell.density))
                                color: Kirigami.Theme.textColor
                            }
                        }
                    }
                }
            }

            // "dots" indicator style
            Flow {
                visible: cell.eventIndicatorStyle === "dots" && cell.visibleDotCount > 0
                anchors.fill: parent
                spacing: 3

                Repeater {
                    model: cell.visibleDotCount

                    delegate: Rectangle {
                        id: dotDelegate
                        required property int index
                        readonly property var ev: cell.dayEvents[index]

                        width: Math.round(7 * cell.density)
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
