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
    id: agenda

    required property EventStore eventStore
    property real density: 1.0
    property bool showCloseButton: false
    property bool compactBottomStrip: true

    signal closeRequested()

    readonly property var selectedEvents: eventStore.eventsForDateKey(eventStore.selectedDateKey)

    readonly property int desiredHeight: {
        const bodyH = selectedEvents.length === 0
            ? emptyRow.implicitHeight
            : Math.max(eventList.contentHeight, Math.round(Kirigami.Units.gridUnit * 2.4 * density));
        return headerRow.implicitHeight
            + agenda.spacing
            + bodyH
            + Math.round(Kirigami.Units.smallSpacing * density);
    }

    clip: true
    spacing: Math.max(2, Math.round(Kirigami.Units.smallSpacing * 0.75 * density))

    // Selected day header bar
    RowLayout {
        id: headerRow
        Layout.fillWidth: true
        spacing: Math.round(Kirigami.Units.smallSpacing * agenda.density)

        Kirigami.Heading {
            Layout.fillWidth: true
            level: 4
            type: Kirigami.Heading.Type.Primary
            elide: Text.ElideRight
            color: Kirigami.Theme.textColor
            text: agenda.eventStore.selectedDate.toLocaleDateString(Qt.locale(), Locale.LongFormat)
        }

        Rectangle {
            visible: agenda.selectedEvents.length > 0
            Layout.preferredWidth: countLabel.implicitWidth + Math.round(10 * agenda.density)
            Layout.preferredHeight: Math.round(18 * agenda.density)
            radius: height / 2
            color: Qt.alpha(Kirigami.Theme.highlightColor, 0.18)

            PlasmaComponents.Label {
                id: countLabel
                anchors.centerIn: parent
                text: i18np("%1 event", "%1 events", agenda.selectedEvents.length)
                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.95)
                color: Kirigami.Theme.textColor
            }
        }

        PlasmaComponents.ToolButton {
            visible: agenda.showCloseButton
            icon.name: "window-close"
            display: PlasmaComponents.AbstractButton.IconOnly
            Accessible.name: i18n("Close Agenda")
            onClicked: agenda.closeRequested()
        }
    }

    // Compact single-line empty state for bottom strip (zero dead space)
    RowLayout {
        id: emptyRow
        visible: agenda.selectedEvents.length === 0 && agenda.compactBottomStrip
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            source: "view-calendar-day"
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            opacity: 0.65
        }

        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: i18n("No events scheduled")
            font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * agenda.density)
            color: Kirigami.Theme.disabledTextColor
            elide: Text.ElideRight
        }

        PlasmaComponents.ToolButton {
            icon.name: "list-add"
            text: i18n("Add in Merkuro")
            display: PlasmaComponents.AbstractButton.TextBesideIcon
            font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * agenda.density)
            onClicked: agenda.eventStore.openMerkuro()
        }
    }

    // Scrollable event list (visible when events exist, or in tall side-by-side mode)
    PlasmaComponents.ScrollView {
        visible: agenda.selectedEvents.length > 0 || !agenda.compactBottomStrip
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true

        ListView {
            id: eventList
            model: agenda.selectedEvents
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            spacing: Math.max(3, Math.round(Kirigami.Units.smallSpacing * 0.75 * agenda.density))

            delegate: Rectangle {
                id: itemCard
                required property var modelData

                width: eventList.width
                implicitHeight: cardContent.implicitHeight + Math.round(Kirigami.Units.smallSpacing * 1.25 * agenda.density)
                radius: Math.round(Kirigami.Units.cornerRadius * agenda.density)
                color: Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.65)
                border.width: 1
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.1)

                readonly property string accentColor: (modelData && modelData.color && String(modelData.color).length > 0)
                    ? String(modelData.color)
                    : Kirigami.Theme.highlightColor

                RowLayout {
                    id: cardContent
                    anchors.fill: parent
                    anchors.margins: Math.round(Kirigami.Units.smallSpacing * 0.65 * agenda.density)
                    spacing: Math.round(Kirigami.Units.smallSpacing * agenda.density)

                    Rectangle {
                        Layout.preferredWidth: 4
                        Layout.fillHeight: true
                        radius: 2
                        color: itemCard.accentColor
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: itemCard.modelData ? itemCard.modelData.title : ""
                                font.bold: true
                                font.pixelSize: Math.round(Kirigami.Theme.defaultFont.pixelSize * Math.min(1.08, 0.95 * agenda.density))
                                elide: Text.ElideRight
                                color: Kirigami.Theme.textColor
                            }

                            Rectangle {
                                id: calBadgePill
                                visible: Boolean(itemCard.modelData && itemCard.modelData.calendarName)
                                Layout.maximumWidth: Math.max(80, Math.round(itemCard.width * 0.4))
                                Layout.preferredWidth: Math.min(calNameLabel.implicitWidth + 10, Layout.maximumWidth)
                                Layout.preferredHeight: calNameLabel.implicitHeight + 4
                                radius: height / 2
                                color: Qt.alpha(itemCard.accentColor, 0.22)
                                border.width: 1
                                border.color: Qt.alpha(itemCard.accentColor, 0.45)

                                PlasmaComponents.Label {
                                    id: calNameLabel
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 5
                                    anchors.rightMargin: 5
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: itemCard.modelData ? (itemCard.modelData.calendarName || "") : ""
                                    font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.85)
                                    color: Kirigami.Theme.textColor
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            PlasmaComponents.Label {
                                text: agenda.eventStore.formatTimeRange(itemCard.modelData)
                                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * agenda.density)
                                color: Kirigami.Theme.disabledTextColor
                            }

                            Kirigami.Icon {
                                visible: Boolean(itemCard.modelData && itemCard.modelData.isRecurring)
                                source: "view-refresh"
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.8
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small * 0.8
                                opacity: 0.7
                            }
                        }

                        RowLayout {
                            visible: Boolean(itemCard.modelData && itemCard.modelData.location)
                            Layout.fillWidth: true
                            spacing: 4

                            Kirigami.Icon {
                                source: "mark-location"
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.85
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small * 0.85
                                color: Kirigami.Theme.disabledTextColor
                            }

                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: itemCard.modelData ? (itemCard.modelData.location || "") : ""
                                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * agenda.density)
                                elide: Text.ElideRight
                                color: Kirigami.Theme.disabledTextColor
                            }
                        }
                    }
                }
            }

            Kirigami.PlaceholderMessage {
                anchors.centerIn: parent
                width: Math.min(parent.width - Kirigami.Units.largeSpacing * 2, Kirigami.Units.gridUnit * 18)
                visible: agenda.selectedEvents.length === 0 && !agenda.compactBottomStrip
                icon.name: "view-calendar-day"
                text: i18n("No events scheduled")
                helpfulAction: Kirigami.Action {
                    icon.name: "list-add"
                    text: i18n("Add in Merkuro Calendar")
                    onTriggered: agenda.eventStore.openMerkuro()
                }
            }
        }
    }
}
