/*
 * Settings page: automatic check timer, the widget's icon and popup size.
 * Plasma fills in and saves the cfg_* properties, one per <entry> in main.xml.
 */
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.iconthemes as KIconThemes

KCM.SimpleKCM {
    id: page

    property bool cfg_autoRefresh
    property int cfg_refreshMinutes
    property bool cfg_useCustomTimer
    property int cfg_customTimerValue
    property int cfg_customTimerUnit
    property bool cfg_useCustomIcon
    property string cfg_customIcon
    property int cfg_popupWidth
    property int cfg_popupHeight
    // defaults handed in by Plasma (declared to avoid "no such property" warnings)
    property bool cfg_autoRefreshDefault
    property int cfg_refreshMinutesDefault
    property bool cfg_useCustomTimerDefault
    property int cfg_customTimerValueDefault
    property int cfg_customTimerUnitDefault
    property bool cfg_useCustomIconDefault
    property string cfg_customIconDefault
    property int cfg_popupWidthDefault
    property int cfg_popupHeightDefault

    // preset intervals, in minutes; the combo's last entry is "Custom…"
    readonly property var presets: [1, 5, 10, 15, 30, 60]

    // a value saved by the old spin box that is not a preset becomes custom
    Component.onCompleted: {
        if (!cfg_useCustomTimer && presets.indexOf(cfg_refreshMinutes) < 0) {
            cfg_customTimerValue = cfg_refreshMinutes;
            cfg_customTimerUnit = 1;
            cfg_useCustomTimer = true;
        }
    }

    Kirigami.FormLayout {
        id: form

        QQC2.CheckBox {
            Kirigami.FormData.label: i18n("Automatic checks:")
            text: i18n("Check models automatically")
            checked: page.cfg_autoRefresh
            onToggled: page.cfg_autoRefresh = checked
        }

        QQC2.ComboBox {
            id: presetBox
            Kirigami.FormData.label: i18n("Check every:")
            enabled: page.cfg_autoRefresh
            model: [
                i18n("1 minute"), i18n("5 minutes"), i18n("10 minutes"),
                i18n("15 minutes"), i18n("30 minutes"), i18n("1 hour"),
                i18n("Custom…")
            ]
            currentIndex: page.cfg_useCustomTimer
                          ? page.presets.length
                          : Math.max(0, page.presets.indexOf(page.cfg_refreshMinutes))
            onActivated: function(index) {
                if (index < page.presets.length) {
                    page.cfg_useCustomTimer = false;
                    page.cfg_refreshMinutes = page.presets[index];
                } else {
                    page.cfg_useCustomTimer = true;
                }
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Custom interval:")
            visible: page.cfg_useCustomTimer
            enabled: page.cfg_autoRefresh

            QQC2.SpinBox {
                from: page.cfg_customTimerUnit === 0 ? 10 : 1
                to: 9999
                editable: true
                value: page.cfg_customTimerValue
                onValueModified: page.cfg_customTimerValue = value
            }
            QQC2.ComboBox {
                model: [i18n("seconds"), i18n("minutes"), i18n("hours")]
                currentIndex: page.cfg_customTimerUnit
                onActivated: function(index) { page.cfg_customTimerUnit = index }
            }
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: i18n("Widget icon:")
            text: i18n("Use a custom icon instead of the robot")
            checked: page.cfg_useCustomIcon
            onToggled: page.cfg_useCustomIcon = checked
        }

        QQC2.Button {
            enabled: page.cfg_useCustomIcon
            icon.name: page.cfg_customIcon
            text: page.cfg_customIcon !== "" ? page.cfg_customIcon : i18n("Choose…")
            onClicked: iconDialog.open()
        }

        Item { Kirigami.FormData.isSection: true }

        // "px" is a separate label: a suffix inside the spin box text fails
        // its integer validator and typed values would never be accepted.
        RowLayout {
            Kirigami.FormData.label: i18n("Widget width:")
            QQC2.SpinBox {
                id: widthBox
                from: 400
                to: 1400
                stepSize: 10
                editable: true
                // commit on Enter / focus loss / arrows
                onValueModified: page.cfg_popupWidth = value
            }
            QQC2.Label { text: i18n("px") }
            // keep the box in sync (e.g. after "Reset size") without
            // breaking the binding the way assigning `value` would
            Binding {
                target: widthBox
                property: "value"
                value: page.cfg_popupWidth
                restoreMode: Binding.RestoreNone
            }
            // also apply while typing, so Apply lights up immediately
            Connections {
                target: widthBox.contentItem
                ignoreUnknownSignals: true
                function onTextEdited() {
                    var v = parseInt(widthBox.contentItem.text);
                    if (!isNaN(v) && v >= widthBox.from && v <= widthBox.to)
                        page.cfg_popupWidth = v;
                }
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Widget height:")
            QQC2.SpinBox {
                id: heightBox
                from: 360
                to: 1200
                stepSize: 10
                editable: true
                // commit on Enter / focus loss / arrows
                onValueModified: page.cfg_popupHeight = value
            }
            QQC2.Label { text: i18n("px") }
            // keep the box in sync (e.g. after "Reset size") without
            // breaking the binding the way assigning `value` would
            Binding {
                target: heightBox
                property: "value"
                value: page.cfg_popupHeight
                restoreMode: Binding.RestoreNone
            }
            // also apply while typing, so Apply lights up immediately
            Connections {
                target: heightBox.contentItem
                ignoreUnknownSignals: true
                function onTextEdited() {
                    var v = parseInt(heightBox.contentItem.text);
                    if (!isNaN(v) && v >= heightBox.from && v <= heightBox.to)
                        page.cfg_popupHeight = v;
                }
            }
        }

        QQC2.Button {
            icon.name: "edit-reset"
            text: i18n("Reset size")
            enabled: page.cfg_popupWidth !== page.cfg_popupWidthDefault ||
                     page.cfg_popupHeight !== page.cfg_popupHeightDefault
            onClicked: {
                page.cfg_popupWidth = page.cfg_popupWidthDefault;
                page.cfg_popupHeight = page.cfg_popupHeightDefault;
            }
        }
    }

    KIconThemes.IconDialog {
        id: iconDialog
        title: i18n("Choose an icon")
        onIconNameChanged: {
            if (iconName !== "") {
                page.cfg_customIcon = iconName;
                page.cfg_useCustomIcon = true;
            }
        }
    }
}
