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
    id: compactRoot

    required property EventStore eventStore
    signal toggleRequested()

    readonly property int todayCount: eventStore.eventsForDateKey(eventStore.todayDateKey).length

    Layout.minimumWidth: Kirigami.Units.iconSizes.medium
    Layout.minimumHeight: Kirigami.Units.iconSizes.medium
    Layout.preferredWidth: Kirigami.Units.iconSizes.large
    Layout.preferredHeight: Kirigami.Units.iconSizes.large

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height) - 4
        height: width
        radius: Kirigami.Units.cornerRadius
        color: mouseArea.containsMouse
            ? Qt.alpha(Kirigami.Theme.highlightColor, 0.22)
            : Qt.alpha(Kirigami.Theme.backgroundColor, 0.75)
        border.width: 1
        border.color: Kirigami.Theme.highlightColor

        // Top calendar header stripe
        Rectangle {
            id: topBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: Math.max(4, Math.round(parent.height * 0.24))
            radius: parent.radius
            color: Kirigami.Theme.highlightColor

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.radius
                color: parent.color
            }
        }

        PlasmaComponents.Label {
            anchors.top: topBar.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: String(compactRoot.eventStore.todayDate.getDate())
            font.bold: true
            font.pixelSize: Math.max(10, Math.round(parent.height * 0.44))
            color: Kirigami.Theme.textColor
        }

        // Event count badge
        Rectangle {
            visible: compactRoot.todayCount > 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: -2
            width: Math.max(badgeText.implicitWidth + 6, 14)
            height: 14
            radius: 7
            color: Kirigami.Theme.highlightColor
            border.width: 1
            border.color: Kirigami.Theme.backgroundColor

            PlasmaComponents.Label {
                id: badgeText
                anchors.centerIn: parent
                text: compactRoot.todayCount > 9 ? "9+" : String(compactRoot.todayCount)
                font.pixelSize: 9
                font.bold: true
                color: Kirigami.Theme.highlightedTextColor
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        onClicked: compactRoot.toggleRequested()
    }
}
