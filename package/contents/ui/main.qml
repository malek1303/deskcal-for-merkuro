/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    switchWidth: Kirigami.Units.gridUnit * 18
    switchHeight: Kirigami.Units.gridUnit * 16

    Plasmoid.backgroundHints: {
        switch (Plasmoid.configuration.backgroundStyle) {
        case "transparent":
            return PlasmaCore.Types.NoBackground;
        case "translucent":
            return PlasmaCore.Types.TranslucentBackground | PlasmaCore.Types.ConfigurableBackground;
        case "standard":
        default:
            return PlasmaCore.Types.DefaultBackground;
        }
    }

    EventStore {
        id: calendarEventStore
        firstDayOfWeekConfig: Plasmoid.configuration.firstDayOfWeek
        refreshIntervalMinutes: Plasmoid.configuration.refreshIntervalMinutes
        disabledCalendarIds: Plasmoid.configuration.disabledCalendarIds
    }

    compactRepresentation: CompactRepresentation {
        eventStore: calendarEventStore
        onToggleRequested: root.expanded = !root.expanded
    }

    fullRepresentation: FullRepresentation {
        eventStore: calendarEventStore
        backgroundStyle: Plasmoid.configuration.backgroundStyle
        layoutOrientation: Plasmoid.configuration.layoutOrientation
        eventIndicatorStyle: Plasmoid.configuration.eventIndicatorStyle
        maxVisibleEvents: Plasmoid.configuration.maxVisibleEvents
        uiDensity: Plasmoid.configuration.uiDensity
        showWeekNumbers: Plasmoid.configuration.showWeekNumbers
        doubleClickAction: Plasmoid.configuration.doubleClickAction
    }
}
