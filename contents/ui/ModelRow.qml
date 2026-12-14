/*
 * One row in the model list.
 * Status is shown by the colour bar on the left and the coloured status text.
 */
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "status.js" as Status

Rectangle {
    id: row

    // filled in by the ListView delegate
    property var entry: ({})
    property string state: "unknown"
    property string detail: ""
    property string lastChecked: ""

    readonly property url providerIcon:
        entry.provider === "gemini" ? Qt.resolvedUrl("../images/google.svg")
        : entry.provider === "openai" ? Qt.resolvedUrl("../images/openai.svg")
        : Qt.resolvedUrl("../images/default-model.svg")

    signal openRequested()
    signal checkRequested()
    signal notifyToggled(bool value)

    height: Math.max(58, content.implicitHeight + 16)
    radius: 6
    color: rowMouse.containsMouse ? Qt.rgba(0.5, 0.5, 0.5, 0.2) : Qt.rgba(0.5, 0.5, 0.5, 0.12)

    // thin colour bar on the far left: the icon carries the meaning,
    // this just makes a dead model visible from across the room
    Rectangle {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 4
        radius: 2
        color: Status.stateColor(row.state)
    }

    // click anywhere on the row (the buttons sit on top and keep their own
    // clicks) to open the model's detail page
    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.openRequested()
    }

    RowLayout {
        id: content
        anchors { fill: parent; leftMargin: 12; topMargin: 8; rightMargin: 8; bottomMargin: 8 }
        spacing: 8

        // the model's own icon, picked in the form; without one, the same
        // server icon the widget itself uses
        Kirigami.Icon {
            // no icon chosen: the provider's default (Google for Gemini,
            // OpenAI for OpenAI-compatible), shipped in contents/images
            // both default icons are full-colour SVGs, drawn as they are
            // (no mask: a mask would paint them in the text colour)
            source: row.entry.icon || row.providerIcon
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            PlasmaComponents.Label {
                text: row.entry.name || "?"
                font.bold: true
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            PlasmaComponents.Label {
                text: (row.entry.provider === "gemini" ? "Gemini" : "OpenAI-compatible") +
                      " | " + Status.stateLabel(row.state) +
                      (row.lastChecked ? " - " + row.lastChecked : "")
                font.pointSize: 8
                color: Status.isFlagged(row.state) ? Status.stateColor(row.state) : Kirigami.Theme.textColor
                opacity: Status.isFlagged(row.state) ? 1.0 : 0.8
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            // long detail text goes on its own line and wraps
            PlasmaComponents.Label {
                visible: row.detail !== "" && row.detail !== "OK"
                text: row.detail
                font.pointSize: 8
                color: Status.isFlagged(row.state) ? Status.stateColor(row.state) : Kirigami.Theme.textColor
                opacity: Status.isFlagged(row.state) ? 1.0 : 0.8
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        // bell: click to turn notifications on/off for this model.
        // Only shown while auto-check is on (notifications need it).
        PlasmaComponents.ToolButton {
            readonly property bool on: row.entry.notify === true
            visible: row.entry.autoCheck !== false
            icon.name: on ? "notifications" : "notifications-disabled"
            opacity: on ? 1.0 : 0.6
            onClicked: row.notifyToggled(!on)
            QQC2.ToolTip.text: on ? i18n("Notifications on (click to turn off)")
                                  : i18n("Notifications off (click to turn on)")
            QQC2.ToolTip.visible: hovered
        }
        PlasmaComponents.ToolButton {
            icon.name: "view-refresh"
            onClicked: row.checkRequested()
            QQC2.ToolTip.text: i18n("Check now")
            QQC2.ToolTip.visible: hovered
        }
    }
}
