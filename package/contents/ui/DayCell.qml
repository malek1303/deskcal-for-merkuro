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

    readonly property date cellDate: new Date(yearNumber, monthNumber - 1, dayNumber)
    readonly property string dateKey: eventStore.formatDateKey(cellDate)
    readonly property bool isToday: dateKey === eventStore.todayDateKey
    readonly property bool isSelected: dateKey === eventStore.selectedDateKey
    readonly property var dayEvents: eventStore.eventsForDateKey(dateKey)
    readonly property int eventCount: dayEvents.length
    readonly property int visibleCount: Math.min(eventCount, Math.max(1, maxVisibleEvents))
    readonly property int overflowCount: Math.max(0, eventCount - visibleCount)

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

    opacity: isCurrentMonth ? 1.0 : 0.55

    function eventColorFor(ev) {
        if (ev && ev.color && String(ev.color).length > 0) {
            return ev.color;
        }
        return Kirigami.Theme.highlightColor;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.max(2, Math.round(Kirigami.Units.smallSpacing * 0.75 * cell.density))
        spacing: Math.max(1, Math.round(2 * cell.density))

        // Top row: day number + optional count badge
        RowLayout {
            Layout.fillWidth: true
            spacing: 2

            Rectangle {
                id: dayBadge
                Layout.preferredWidth: Math.max(dayLabel.implicitWidth + Math.round(8 * cell.density), Math.round(20 * cell.density))
                Layout.preferredHeight: Math.round(18 * cell.density)
                radius: height / 2
                color: cell.isToday ? Kirigami.Theme.highlightColor : "transparent"

                PlasmaComponents.Label {
                    id: dayLabel
                    anchors.centerIn: parent
                    text: String(cell.dayNumber)
                    font.pixelSize: Math.round(Kirigami.Theme.defaultFont.pixelSize * Math.min(1.15, 0.9 * cell.density))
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

            // "badge" indicator style
            Rectangle {
                visible: cell.eventIndicatorStyle === "badge" && cell.eventCount > 0
                Layout.preferredWidth: Math.max(badgeCountLabel.implicitWidth + Math.round(8 * cell.density), Math.round(18 * cell.density))
                Layout.preferredHeight: Math.round(16 * cell.density)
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
        }

        // "pills" indicator style
        ColumnLayout {
            visible: cell.eventIndicatorStyle === "pills" && cell.eventCount > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Math.max(1, Math.round(2 * cell.density))

            Repeater {
                model: cell.eventCount > 0 ? cell.visibleCount : 0

                delegate: Rectangle {
                    id: pillDelegate
                    required property int index
                    readonly property var ev: cell.dayEvents[index]

                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(15 * cell.density)
                    radius: Math.round(3 * cell.density)
                    color: Qt.alpha(cell.eventColorFor(pillDelegate.ev), 0.2)
                    border.width: 0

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
                            font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * Math.min(1.05, 0.9 * cell.density))
                            color: Kirigami.Theme.textColor
                        }
                    }
                }
            }

            PlasmaComponents.Label {
                visible: cell.overflowCount > 0
                Layout.fillWidth: true
                text: i18n("+%1 more", cell.overflowCount)
                elide: Text.ElideRight
                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.85)
                color: Kirigami.Theme.disabledTextColor
            }

            Item {
                Layout.fillHeight: true
            }
        }

        // "dots" indicator style
        Flow {
            visible: cell.eventIndicatorStyle === "dots" && cell.eventCount > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Math.round(3 * cell.density)

            Repeater {
                model: cell.eventCount > 0 ? cell.visibleCount : 0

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

            PlasmaComponents.Label {
                visible: cell.overflowCount > 0
                text: "+" + cell.overflowCount
                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.85)
                color: Kirigami.Theme.disabledTextColor
            }
        }

        Item {
            visible: cell.eventIndicatorStyle === "badge" || cell.eventCount === 0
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
