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
    id: configGeneral

    property alias cfg_firstDayOfWeek: firstDayCombo.selectedValue
    property alias cfg_refreshIntervalMinutes: refreshSpinBox.value
    property alias cfg_showWeekNumbers: showWeekNumbersCheck.checked
    property alias cfg_doubleClickAction: doubleClickCombo.selectedValue

    Kirigami.FormLayout {
        PlasmaComponents.ComboBox {
            id: firstDayCombo
            Kirigami.FormData.label: i18n("First day of week:")

            property int selectedValue: -1

            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18n("System Locale"), value: -1 },
                { text: i18n("Sunday"), value: 0 },
                { text: i18n("Monday"), value: 1 }
            ]

            onSelectedValueChanged: {
                const idx = indexOfValue(selectedValue);
                if (idx >= 0 && currentIndex !== idx) {
                    currentIndex = idx;
                }
            }
            onActivated: selectedValue = Number(currentValue)
            Component.onCompleted: {
                const idx = indexOfValue(selectedValue);
                currentIndex = idx >= 0 ? idx : 0;
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Auto-refresh interval:")
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.SpinBox {
                id: refreshSpinBox
                from: 0
                to: 180
                stepSize: 5
            }

            PlasmaComponents.Label {
                text: refreshSpinBox.value === 0
                    ? i18n("minutes (disabled)")
                    : i18n("minutes")
                color: Kirigami.Theme.disabledTextColor
            }
        }

        PlasmaComponents.CheckBox {
            id: showWeekNumbersCheck
            Kirigami.FormData.label: i18n("Week numbers:")
            text: i18n("Show ISO week numbers column")
        }

        PlasmaComponents.ComboBox {
            id: doubleClickCombo
            Kirigami.FormData.label: i18n("Double-click day:")

            property string selectedValue: "openMerkuro"

            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18n("Open Merkuro Calendar"), value: "openMerkuro" },
                { text: i18n("Expand day agenda details"), value: "expandDay" }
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
    }
}
