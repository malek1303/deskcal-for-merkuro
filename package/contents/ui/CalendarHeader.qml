/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

RowLayout {
    id: header

    required property EventStore eventStore
    property real density: 1.0
    property bool agendaVisible: true

    signal toggleAgendaRequested()

    Layout.preferredHeight: 30
    Layout.maximumHeight: 30
    spacing: 2

    Kirigami.Heading {
        id: monthYearHeading
        Layout.fillWidth: true
        level: 3
        type: Kirigami.Heading.Type.Primary
        font.weight: Font.DemiBold
        text: header.eventStore.monthName + " " + header.eventStore.year
        elide: Text.ElideRight
        color: Kirigami.Theme.textColor
    }

    PlasmaComponents.BusyIndicator {
        Layout.preferredWidth: Kirigami.Units.iconSizes.small
        Layout.preferredHeight: Kirigami.Units.iconSizes.small
        Layout.rightMargin: 4
        running: header.eventStore.loading
        visible: header.eventStore.loading
    }

    PlasmaComponents.ToolButton {
        implicitHeight: Math.round(26 * header.density)
        icon.name: "go-previous"
        display: PlasmaComponents.AbstractButton.IconOnly
        Accessible.name: i18n("Previous Month")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        PlasmaComponents.ToolTip.text: i18n("Previous Month")
        onClicked: header.eventStore.goToPreviousMonth()
    }

    PlasmaComponents.ToolButton {
        implicitHeight: Math.round(26 * header.density)
        text: i18n("Today")
        display: PlasmaComponents.AbstractButton.TextOnly
        Accessible.name: i18n("Jump to Today")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        PlasmaComponents.ToolTip.text: i18n("Jump to Today")
        onClicked: header.eventStore.goToToday()
    }

    PlasmaComponents.ToolButton {
        implicitHeight: Math.round(26 * header.density)
        icon.name: "go-next"
        display: PlasmaComponents.AbstractButton.IconOnly
        Accessible.name: i18n("Next Month")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        PlasmaComponents.ToolTip.text: i18n("Next Month")
        onClicked: header.eventStore.goToNextMonth()
    }

    Rectangle {
        Layout.preferredWidth: 1
        Layout.preferredHeight: Math.round(16 * header.density)
        Layout.leftMargin: 3
        Layout.rightMargin: 3
        color: Qt.alpha(Kirigami.Theme.textColor, 0.16)
    }

    PlasmaComponents.ToolButton {
        implicitHeight: Math.round(26 * header.density)
        icon.name: "view-refresh"
        display: PlasmaComponents.AbstractButton.IconOnly
        Accessible.name: i18n("Refresh Events")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        PlasmaComponents.ToolTip.text: i18n("Refresh Events")
        onClicked: header.eventStore.refresh()
    }

    PlasmaComponents.ToolButton {
        implicitHeight: Math.round(26 * header.density)
        icon.name: "view-list-details"
        checkable: true
        checked: header.agendaVisible
        display: PlasmaComponents.AbstractButton.IconOnly
        Accessible.name: header.agendaVisible ? i18n("Hide Agenda Strip") : i18n("Show Agenda Strip")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        PlasmaComponents.ToolTip.text: header.agendaVisible ? i18n("Hide Agenda Strip") : i18n("Show Agenda Strip")
        onClicked: header.toggleAgendaRequested()
    }

    PlasmaComponents.ToolButton {
        implicitHeight: Math.round(26 * header.density)
        icon.name: "external-link-symbolic"
        display: PlasmaComponents.AbstractButton.IconOnly
        Accessible.name: i18n("Open Merkuro Calendar")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        PlasmaComponents.ToolTip.text: i18n("Open Merkuro Calendar")
        onClicked: header.eventStore.openMerkuro()
    }
}
