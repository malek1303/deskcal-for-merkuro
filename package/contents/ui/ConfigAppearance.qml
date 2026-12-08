/*
    SPDX-FileCopyrightText: 2026 malek1303
    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

KCM.SimpleKCM {
    id: configAppearance

    property alias cfg_backgroundStyle: backgroundCombo.selectedValue
    property alias cfg_layoutOrientation: layoutCombo.selectedValue
    property alias cfg_eventIndicatorStyle: indicatorCombo.selectedValue
    property alias cfg_maxVisibleEvents: maxEventsSpinBox.value
    property alias cfg_uiDensity: densitySlider.value
    property alias cfg_showAgendaPane: showAgendaCheck.checked

    Kirigami.FormLayout {
        PlasmaComponents.ComboBox {
            id: backgroundCombo
            Kirigami.FormData.label: i18n("Desktop background:")

            property string selectedValue: "standard"

            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18n("Standard Plasma panel background"), value: "standard" },
                { text: i18n("Translucent"), value: "translucent" },
                { text: i18n("Transparent (No background)"), value: "transparent" }
            ]

            onSelectedValueChanged: {
                const idx = indexOfValue(selectedValue);
                if (idx >= 0 && currentIndex !== idx) {
                    currentIndex = idx;
                }
            }
            onActivated: selectedValue = String(currentValue)
            Component.onCompleted: {
                const idx = indexOfValue(selectedValue);
                currentIndex = idx >= 0 ? idx : 0;
            }
        }

        PlasmaComponents.ComboBox {
            id: layoutCombo
            Kirigami.FormData.label: i18n("Layout orientation:")

            property string selectedValue: "below"

            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18n("Agenda below month grid"), value: "below" },
                { text: i18n("Agenda side-by-side"), value: "side" },
                { text: i18n("Month grid only"), value: "gridOnly" }
            ]

            onSelectedValueChanged: {
                const idx = indexOfValue(selectedValue);
                if (idx >= 0 && currentIndex !== idx) {
                    currentIndex = idx;
                }
            }
            onActivated: selectedValue = String(currentValue)
            Component.onCompleted: {
                const idx = indexOfValue(selectedValue);
                currentIndex = idx >= 0 ? idx : 0;
            }
        }

        PlasmaComponents.ComboBox {
            id: indicatorCombo
            Kirigami.FormData.label: i18n("Event indicator style:")

            property string selectedValue: "pills"

            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18n("Title pills"), value: "pills" },
                { text: i18n("Colored dots"), value: "dots" },
                { text: i18n("Event count badge"), value: "badge" }
            ]

            onSelectedValueChanged: {
                const idx = indexOfValue(selectedValue);
                if (idx >= 0 && currentIndex !== idx) {
                    currentIndex = idx;
                }
            }
            onActivated: selectedValue = String(currentValue)
            Component.onCompleted: {
                const idx = indexOfValue(selectedValue);
                currentIndex = idx >= 0 ? idx : 0;
            }
        }

        PlasmaComponents.SpinBox {
            id: maxEventsSpinBox
            Kirigami.FormData.label: i18n("Max events per day cell:")
            from: 1
            to: 8
        }

        RowLayout {
            Kirigami.FormData.label: i18n("UI density scale:")
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Slider {
                id: densitySlider
                from: 0.8
                to: 1.4
                stepSize: 0.1
            }

            PlasmaComponents.Label {
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                text: Math.round(densitySlider.value * 100) + "%"
            }
        }

        PlasmaComponents.CheckBox {
            id: showAgendaCheck
            Kirigami.FormData.label: i18n("Agenda pane:")
            text: i18n("Show selected day agenda strip")
        }
    }
}
