/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore

Rectangle {
    id: cell

    required property EventStore eventStore
    required property int dayNumber
    required property int monthNumber
    required property int yearNumber
    required property bool isCurrentMonth

    property bool showRightDivider: true
    property bool showBottomDivider: true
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

    FontMetrics {
        id: eventFontMetrics
        font.pixelSize: Math.max(9, Math.round(10 * cell.density))
    }

    readonly property int pillSpacing: 1
    readonly property int topRowHeight: 15
    readonly property int availableEventHeight: Math.max(0, height - 4 - topRowHeight - 1)
    readonly property int pillHeight: Math.min(16, Math.max(12, Math.floor((availableEventHeight - 2 * pillSpacing) / 3)))
    readonly property int maxFittingPills: availableEventHeight <= 0
        ? 0
        : Math.max(3, Math.floor((availableEventHeight + pillSpacing) / (pillHeight + pillSpacing)))
    readonly property int singleEventTwoLineHeight: Math.ceil(eventFontMetrics.height * 2.1) + 4

    readonly property bool useTwoLinePills: eventIndicatorStyle === "pills"
        && eventCount === 1
        && availableEventHeight >= singleEventTwoLineHeight

    readonly property int visiblePillCount: eventIndicatorStyle === "pills"
        ? Math.min(eventCount, Math.max(3, maxVisibleEvents), maxFittingPills)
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
    radius: 0
    border.width: 0
    color: {
        if (isSelected) {
            return Qt.alpha(Kirigami.Theme.highlightColor, 0.12);
        }
        if (cellHover.hovered) {
            return Qt.alpha(Kirigami.Theme.textColor, 0.05);
        }
        if (!isCurrentMonth) {
            return Qt.alpha(Kirigami.Theme.backgroundColor, 0.35);
        }
        return "transparent";
    }

    Behavior on color {
        ColorAnimation {
            duration: Kirigami.Units.shortDuration
        }
    }

    HoverHandler {
        id: cellHover
    }

    TapHandler {
        id: cellTap
        acceptedButtons: Qt.LeftButton

        onTapped: {
            cell.eventStore.selectDate(cell.cellDate);
            cell.dayClicked(cell.cellDate);
        }

        onDoubleTapped: {
            cell.eventStore.selectDate(cell.cellDate);
            cell.dayDoubleClicked(cell.cellDate);
            if (cell.doubleClickAction === "openMerkuro") {
                cell.eventStore.openMerkuro();
            }
        }
    }

    function eventColorFor(ev) {
        if (ev && ev.color && String(ev.color).length > 0) {
            return ev.color;
        }
        return Kirigami.Theme.highlightColor;
    }

    function formatDescriptionExcerpt(rawDesc) {
        if (!rawDesc) {
            return "";
        }
        const cleaned = String(rawDesc)
            .split(/\r?\n/)
            .map(line => line.trim())
            .filter(line => line.length > 0)
            .slice(0, 2)
            .join(" ");
        if (cleaned.length <= 160) {
            return cleaned;
        }
        return cleaned.slice(0, 157).trim() + "…";
    }

    function buildEventTooltipSubText(ev) {
        if (!ev) {
            return "";
        }
        const dateStr = cellDate.toLocaleDateString(Qt.locale(), Locale.LongFormat);
        const timeRange = eventStore.formatTimeRange(ev) || i18n("All day");
        const lines = [dateStr + " · " + timeRange];
        if (ev.calendarName) {
            lines.push(i18n("Calendar: %1", ev.calendarName));
        }
        if (ev.location) {
            lines.push(i18n("Location: %1", ev.location));
        }
        const excerpt = formatDescriptionExcerpt(ev.description);
        if (excerpt.length > 0) {
            lines.push(excerpt);
        }
        return lines.join("\n");
    }

    function buildOverflowTooltipSubText() {
        const lines = [];
        for (let i = 0; i < dayEvents.length; ++i) {
            const ev = dayEvents[i];
            if (!ev) {
                continue;
            }
            const timeRange = eventStore.formatTimeRange(ev) || i18n("All day");
            let line = "• " + timeRange + "  " + ev.title;
            if (ev.location) {
                line += " (" + ev.location + ")";
            }
            lines.push(line);
        }
        return lines.join("\n");
    }

    // Refined 1px inset selection border
    Rectangle {
        visible: cell.isSelected
        anchors.fill: parent
        anchors.margins: 1
        radius: 2
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.highlightColor, 0.6)
        z: 3
    }

    // Unified 1px hairline grid dividers
    Rectangle {
        visible: cell.showRightDivider
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: 1
        color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
        z: 2
    }

    Rectangle {
        visible: cell.showBottomDivider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
        z: 2
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        anchors.leftMargin: 3
        anchors.rightMargin: 3
        spacing: 1

        // Top row: circular 15x15 today badge / day number (left) + count/+N overflow (right)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: cell.topRowHeight
            Layout.minimumHeight: cell.topRowHeight
            Layout.maximumHeight: cell.topRowHeight
            spacing: 2

            Rectangle {
                id: dayBadge
                Layout.preferredWidth: Math.max(15, dayLabel.implicitWidth + 5)
                Layout.preferredHeight: 15
                radius: 7.5
                color: cell.isToday ? Kirigami.Theme.highlightColor : "transparent"

                PlasmaComponents.Label {
                    id: dayLabel
                    anchors.centerIn: parent
                    text: String(cell.dayNumber)
                    font.pixelSize: 10
                    font.bold: cell.isToday || cell.isSelected
                    opacity: cell.isToday ? 1.0 : (cell.isCurrentMonth ? 0.92 : 0.4)
                    color: cell.isToday ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                }
            }

            Item {
                Layout.fillWidth: true
            }

            // Explicit "badge" mode
            Rectangle {
                visible: cell.eventIndicatorStyle === "badge" && cell.eventCount > 0
                Layout.preferredWidth: Math.max(15, badgeCountLabel.implicitWidth + 5)
                Layout.preferredHeight: 15
                radius: 7.5
                color: Kirigami.Theme.highlightColor

                PlasmaComponents.Label {
                    id: badgeCountLabel
                    anchors.centerIn: parent
                    text: String(cell.eventCount)
                    font.pixelSize: 9
                    font.bold: true
                    color: Kirigami.Theme.highlightedTextColor
                }
            }

            // Subtle +N overflow label with hover tooltip listing all day events
            PlasmaComponents.Label {
                visible: cell.overflowCount > 0 && cell.eventIndicatorStyle !== "badge"
                leftPadding: 2
                rightPadding: 1
                text: "+" + cell.overflowCount
                font.pixelSize: 9
                font.weight: Font.Medium
                color: overflowToolTip.containsMouse
                    ? Kirigami.Theme.textColor
                    : Kirigami.Theme.disabledTextColor

                PlasmaCore.ToolTipArea {
                    id: overflowToolTip
                    anchors.fill: parent
                    active: cell.overflowCount > 0 && cell.eventIndicatorStyle !== "badge"
                    interactive: false
                    hideOnClick: true
                    textFormat: Text.PlainText
                    mainText: cell.cellDate.toLocaleDateString(Qt.locale(), Locale.LongFormat)
                    subText: cell.overflowCount > 0 ? cell.buildOverflowTooltipSubText() : ""
                }
            }
        }

        // Clipped Event Pills / Dots Area
        Item {
            id: eventsArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            visible: cell.eventCount > 0 && cell.eventIndicatorStyle !== "badge"
            opacity: cell.isCurrentMonth ? 1.0 : 0.6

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
                        height: cell.useTwoLinePills
                            ? cell.singleEventTwoLineHeight
                            : cell.pillHeight
                        clip: true
                        radius: 3
                        border.width: pillToolTip.containsMouse ? 1 : 0
                        border.color: Qt.alpha(cell.eventColorFor(pillDelegate.ev), 0.55)
                        color: Qt.alpha(
                            cell.eventColorFor(pillDelegate.ev),
                            pillToolTip.containsMouse ? 0.36 : 0.22
                        )

                        Behavior on color {
                            ColorAnimation {
                                duration: Kirigami.Units.shortDuration
                            }
                        }

                        // Rounded inset accent bar
                        Rectangle {
                            anchors.left: parent.left
                            anchors.leftMargin: 3
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2
                            height: Math.max(6, parent.height - 4)
                            radius: 1
                            color: cell.eventColorFor(pillDelegate.ev)
                        }

                        PlasmaComponents.Label {
                            id: titleLabel
                            anchors.fill: parent
                            leftPadding: 7
                            rightPadding: 3
                            topPadding: 0
                            bottomPadding: 0
                            verticalAlignment: Text.AlignVCenter
                            text: pillDelegate.ev ? pillDelegate.ev.title : ""
                            wrapMode: cell.useTwoLinePills ? Text.WordWrap : Text.NoWrap
                            maximumLineCount: cell.useTwoLinePills ? 2 : 1
                            lineHeight: 1.05
                            lineHeightMode: Text.ProportionalHeight
                            elide: Text.ElideRight
                            font.pixelSize: cell.useTwoLinePills
                                ? eventFontMetrics.font.pixelSize
                                : Math.max(8.5, Math.min(10, Math.floor(cell.pillHeight - 3)))
                            color: Kirigami.Theme.textColor
                        }

                        PlasmaCore.ToolTipArea {
                            id: pillToolTip
                            anchors.fill: parent
                            active: Boolean(pillDelegate.ev)
                            interactive: false
                            hideOnClick: true
                            textFormat: Text.PlainText
                            mainText: pillDelegate.ev ? pillDelegate.ev.title : ""
                            subText: pillDelegate.ev ? cell.buildEventTooltipSubText(pillDelegate.ev) : ""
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

                        width: Math.max(5, Math.round(6.5 * cell.density))
                        height: width
                        radius: width / 2
                        color: cell.eventColorFor(dotDelegate.ev)
                    }
                }
            }
        }

        Item {
            visible: !eventsArea.visible
            Layout.fillHeight: true
        }
    }
}
