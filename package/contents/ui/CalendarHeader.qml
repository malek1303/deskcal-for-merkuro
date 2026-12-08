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

    Layout.maximumHeight: Math.round(30 * density)
    spacing: Math.max(2, Math.round(Kirigami.Units.smallSpacing * 0.75 * density))

    Kirigami.Heading {
        id: monthYearHeading
        Layout.fillWidth: true
        level: 4
        type: Kirigami.Heading.Type.Primary
        text: header.eventStore.monthName + " " + header.eventStore.year
        elide: Text.ElideRight
        color: Kirigami.Theme.textColor
    }

    PlasmaComponents.BusyIndicator {
        Layout.preferredWidth: Kirigami.Units.iconSizes.small
        Layout.preferredHeight: Kirigami.Units.iconSizes.small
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
        icon.name: "go-jump-today"
        text: i18n("Today")
        display: PlasmaComponents.AbstractButton.TextBesideIcon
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
        icon.name: "view-calendar"
        text: i18n("Open Merkuro")
        display: header.width > Kirigami.Units.gridUnit * 28
            ? PlasmaComponents.AbstractButton.TextBesideIcon
            : PlasmaComponents.AbstractButton.IconOnly
        Accessible.name: i18n("Open Merkuro Calendar")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        PlasmaComponents.ToolTip.text: i18n("Open Merkuro Calendar")
        onClicked: header.eventStore.openMerkuro()
    }
}
