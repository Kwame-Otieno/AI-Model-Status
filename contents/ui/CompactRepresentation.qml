/*
 * AI Model Status - panel icon.
 *
 * Default: the widget's robot icon, tinted by the worst state of all models:
 * green = all working, orange = a model has high demand, red = a model is
 * down. If the user picked a custom icon in the settings, that icon is shown
 * alone, untinted.
 * Deliberately no tooltip and no coloured dots: a red dot in a panel
 * reads as a "recording" indicator.
 */
import QtQuick
import org.kde.kirigami as Kirigami
import "status.js" as Status

MouseArea {
    id: compactRoot

    // filled in by main.qml
    property var models: []
    property var statuses: ({})
    property var history: ({})       // {name: [{t, s}]}, last finished checks
    property string customIcon: ""   // from the settings; empty = status icon

    // Ask the PlasmoidItem itself to open the popup. Do not poke
    // Plasmoid.expanded from here: this file has no id for the
    // PlasmoidItem, and the attached property silently does nothing
    // in that context, which looks like "the widget is dead".
    signal toggleRequested()

    readonly property var stateList: {
        var out = [];
        for (var i = 0; i < models.length; i++) {
            var s = statuses[models[i].name];
            out.push((s && s.state) ? s.state : "unknown");
        }
        return out;
    }
    readonly property string st: Status.worstState(stateList)
    readonly property bool hasCustomIcon: customIcon !== ""

    // Colour of the robot. A model that is being re-checked ("checking") or
    // was never checked keeps its last finished result, so the colour does
    // not flicker on every check cycle. No finished result at all = neutral.
    readonly property color robotColor: {
        var finals = [];
        for (var i = 0; i < models.length; i++) {
            var n = models[i].name;
            var s = statuses[n];
            var state = (s && s.state) ? s.state : "unknown";
            if (state === "checking" || state === "unknown") {
                var h = history[n];
                state = (h && h.length > 0) ? h[h.length - 1].s : "unknown";
            }
            if (state !== "checking" && state !== "unknown") finals.push(state);
        }
        if (finals.length === 0) return Kirigami.Theme.textColor;
        return Status.stateColor(Status.worstState(finals));
    }

    implicitWidth: Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.smallSpacing * 2
    implicitHeight: Kirigami.Units.iconSizes.smallMedium

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onClicked: compactRoot.toggleRequested()

    Kirigami.Icon {
        id: mainIcon
        anchors.centerIn: parent
        width: Kirigami.Units.iconSizes.smallMedium
        height: width
        // robot.svg ships with the widget (contents/images); it is a single
        // colour shape, tinted like the rest of the panel
        source: compactRoot.hasCustomIcon ? compactRoot.customIcon
                                          : Qt.resolvedUrl("../images/robot.svg")
        isMask: !compactRoot.hasCustomIcon
        color: compactRoot.hasCustomIcon ? Kirigami.Theme.textColor
                                         : compactRoot.robotColor
        active: compactRoot.containsMouse
    }
}
