/*
 * Detail page for one model, opened by clicking its row in the list.
 * Shows the current status and the check history as a graph: one bar per
 * check, newest on the right, coloured by state. Owns no state; the parent
 * hands everything in and reacts to backRequested / checkRequested.
 */
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "status.js" as Status

Item {
    id: page

    property var entry: ({})
    property string modelState: "unknown"
    property string detail: ""
    property string lastChecked: ""
    property var history: []          // [{t: epoch ms, s: state}], oldest first

    readonly property int barCount: 60
    readonly property var recent: Status.recentChecks(history, barCount)
    readonly property var counts: Status.historyCounts(recent)

    readonly property url providerIcon:
        entry.provider === "gemini" ? Qt.resolvedUrl("../images/google.svg")
        : entry.provider === "openai" ? Qt.resolvedUrl("../images/openai.svg")
        : Qt.resolvedUrl("../images/default-model.svg")

    signal backRequested()
    signal checkRequested()
    signal editRequested()
    signal removeRequested()

    // deleting asks for a second click, and cancels itself after a few seconds
    property bool confirmDelete: false
    Timer {
        id: confirmTimer
        interval: 4000
        onTriggered: page.confirmDelete = false
    }

    function timeText(ms) {
        return Qt.formatDateTime(new Date(ms), "ddd HH:mm");
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ---------------- top bar ----------------
        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.ToolButton {
                icon.name: "go-previous"
                text: i18n("Back")
                onClicked: page.backRequested()
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.Button {
                icon.name: "view-refresh"
                text: i18n("Check now")
                onClicked: page.checkRequested()
            }
            PlasmaComponents.Button {
                icon.name: "document-edit"
                text: i18n("Edit")
                onClicked: page.editRequested()
            }
            PlasmaComponents.Button {
                icon.name: "edit-delete"
                text: page.confirmDelete ? i18n("Confirm delete") : i18n("Delete")
                onClicked: {
                    if (page.confirmDelete) {
                        page.confirmDelete = false;
                        confirmTimer.stop();
                        page.removeRequested();
                    } else {
                        page.confirmDelete = true;
                        confirmTimer.restart();
                    }
                }
            }
        }

        // ---------------- title + current status ----------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Kirigami.Icon {
                // no icon chosen: the provider's default (Google for Gemini,
                // OpenAI for OpenAI-compatible), shipped in contents/images
                // both default icons are full-colour SVGs, drawn as they are
                // (no mask: a mask would paint them in the text colour)
                source: page.entry.icon || page.providerIcon
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
                Layout.alignment: Qt.AlignTop
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                PlasmaComponents.Label {
                    text: page.entry.name || "?"
                    font.bold: true
                    font.pointSize: 12
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                PlasmaComponents.Label {
                    text: (page.entry.provider === "gemini" ? "Gemini" : "OpenAI-compatible") +
                          " | " + (page.entry.modelId || "?")
                    font.pointSize: 8
                    opacity: 0.7
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                PlasmaComponents.Label {
                    text: Status.stateLabel(page.modelState) +
                          (page.lastChecked ? " - " + page.lastChecked : "")
                    font.bold: true
                    color: Status.stateColor(page.modelState)
                    Layout.fillWidth: true
                }
                PlasmaComponents.Label {
                    visible: page.detail !== "" && page.detail !== "OK"
                    text: page.detail
                    font.pointSize: 8
                    color: Status.isFlagged(page.modelState)
                           ? Status.stateColor(page.modelState) : Kirigami.Theme.textColor
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        // ---------------- history graph ----------------
        PlasmaComponents.Label {
            text: i18n("Check history")
            font.bold: true
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 110
            radius: 6
            color: Qt.rgba(0.5, 0.5, 0.5, 0.12)

            ColumnLayout {
                anchors { fill: parent; margins: 10 }
                spacing: 6

                RowLayout {
                    id: bars
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 2

                    Repeater {
                        model: page.barCount
                        delegate: Rectangle {
                            id: bar
                            required property int index
                            // empty slots on the left until enough checks exist
                            readonly property var chk: {
                                var offset = page.barCount - page.recent.length;
                                return bar.index >= offset ? page.recent[bar.index - offset] : null;
                            }

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            radius: 2
                            color: bar.chk ? Status.stateColor(bar.chk.s) : Kirigami.Theme.textColor
                            opacity: bar.chk ? (hover.hovered ? 0.8 : 1.0) : 0.12

                            HoverHandler { id: hover }
                            QQC2.ToolTip.visible: hover.hovered && bar.chk !== null
                            QQC2.ToolTip.text: bar.chk
                                ? Status.stateLabel(bar.chk.s) + " - " + page.timeText(bar.chk.t)
                                : ""
                        }
                    }
                }

                // time axis: oldest check on the left, newest on the right
                RowLayout {
                    Layout.fillWidth: true
                    visible: page.recent.length > 0
                    PlasmaComponents.Label {
                        text: page.recent.length > 0 ? page.timeText(page.recent[0].t) : ""
                        font.pointSize: 7
                        opacity: 0.6
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents.Label {
                        text: page.recent.length > 0
                              ? page.timeText(page.recent[page.recent.length - 1].t) : ""
                        font.pointSize: 7
                        opacity: 0.6
                    }
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                visible: page.recent.length === 0
                text: i18n("No checks recorded yet.\nPress Check now.")
                horizontalAlignment: Text.AlignHCenter
                opacity: 0.6
            }
        }

        // ---------------- summary + legend ----------------
        PlasmaComponents.Label {
            visible: page.recent.length > 0
            text: i18n("%1% working over the last %2 checks",
                       Status.uptimePercent(page.recent), page.recent.length)
            font.pointSize: 9
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            visible: page.recent.length > 0

            RowLayout {
                spacing: 5
                Rectangle { width: 10; height: 10; radius: 2; color: Status.stateColor("active") }
                PlasmaComponents.Label {
                    text: i18n("Working: %1", page.counts.active); font.pointSize: 8
                }
            }
            RowLayout {
                spacing: 5
                Rectangle { width: 10; height: 10; radius: 2; color: Status.stateColor("ratelimited") }
                PlasmaComponents.Label {
                    text: i18n("High demand: %1", page.counts.ratelimited); font.pointSize: 8
                }
            }
            RowLayout {
                spacing: 5
                Rectangle { width: 10; height: 10; radius: 2; color: Status.stateColor("quota") }
                PlasmaComponents.Label {
                    text: i18n("Quota / unavailable: %1", page.counts.down); font.pointSize: 8
                }
            }
            Item { Layout.fillWidth: true }
        }

        Item { Layout.fillHeight: true }
    }
}
