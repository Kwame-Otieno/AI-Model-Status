/*
 * Popup / full representation.
 *
 * Owns no configuration: it renders `models` + `statuses` handed to it by
 * main.qml and emits requests for every mutation. main.qml persists.
 *
 * Sizing: Plasma reads the Layout attached properties on this root item
 * (that is what stock plasmoids do) and implicitWidth/implicitHeight
 * elsewhere. Both are pinned, plus the minimums, so the window cannot
 * collapse to a clipped 20x20 box or shrink when the form appears.
 */
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "status.js" as Status

Item {
    id: fullRep

    property var models: []
    property var statuses: ({})
    property var history: ({})
    property var savedKeys: []

    signal checkAllRequested()
    signal configureRequested()
    signal checkModelRequested(string name)
    signal modelAdded(var entry)
    signal modelUpdated(int index, var entry)
    signal modelRemoved(int index)
    signal notifyToggled(int index, bool value)
    signal keyAdded(var entry)
    signal keyUpdated(int index, var entry, int exceptIndex)
    signal keyRemoved(int index)

    // true while the icon picker window is open
    readonly property bool keepOpen: modelForm.pickerOpen

    // popup size, set in the widget settings (main.qml passes the values in)
    property int popupWidth: 470
    property int popupHeight: 460

    implicitWidth: popupWidth
    implicitHeight: popupHeight
    Layout.minimumWidth: popupWidth
    Layout.minimumHeight: popupHeight
    Layout.preferredWidth: popupWidth
    Layout.preferredHeight: popupHeight
    Layout.maximumWidth: popupWidth
    Layout.maximumHeight: popupHeight

    property int editingIndex: -1

    // name of the model whose detail page is open ("" = show the list)
    property string detailName: ""

    // true while the saved API keys page is open
    property bool keysOpen: false

    function entryByName(name) {
        for (var i = 0; i < models.length; i++)
            if (models[i].name === name) return models[i];
        return null;
    }

    onModelsChanged: {
        // model removed or renamed while its page was open: back to the list
        if (detailName !== "" && !entryByName(detailName)) detailName = "";
    }

    function stateOf(name) {
        var s = statuses[name];
        return (s && s.state) ? s.state : "unknown";
    }

    function indexOfName(name) {
        for (var i = 0; i < models.length; i++)
            if (models[i].name === name) return i;
        return -1;
    }

    function editModel(i) {
        var m = models[i];
        if (!m) return;
        editingIndex = i;
        modelForm.loadEntry(m);
        modelForm.visible = true;
    }

    ColumnLayout {
        id: listPage
        visible: fullRep.detailName === "" && !fullRep.keysOpen
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // ---------------- header ----------------
        RowLayout {
            Layout.fillWidth: true

            PlasmaComponents.Label {
                text: i18n("AI Models")
                font.bold: true
                font.pointSize: 12
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.ToolButton {
                icon.name: "configure"
                onClicked: fullRep.configureRequested()
                QQC2.ToolTip.text: i18n("Settings")
                QQC2.ToolTip.visible: hovered
            }
            PlasmaComponents.Button {
                icon.name: "dialog-password"
                text: i18n("API keys")
                onClicked: {
                    modelForm.visible = false;
                    fullRep.keysOpen = true;
                }
            }
            PlasmaComponents.Button {
                icon.name: "view-refresh"
                text: i18n("Check all")
                enabled: fullRep.models.length > 0
                onClicked: fullRep.checkAllRequested()
            }
            PlasmaComponents.Button {
                icon.name: "list-add"
                text: i18n("Add")
                onClicked: {
                    if (!modelForm.visible) modelForm.reset();
                    modelForm.visible = !modelForm.visible;
                }
            }
        }

        // ---------------- add / edit form ----------------
        ModelForm {
            id: modelForm
            savedKeys: fullRep.savedKeys
            models: fullRep.models

            onKeyDeleteRequested: function(index) { fullRep.keyRemoved(index) }

            onSaveRequested: function(entry, keyChange) {
                // the key goes first so the model's check can find it
                if (keyChange) {
                    if (keyChange.op === "add") fullRep.keyAdded(keyChange.key);
                    else fullRep.keyUpdated(keyChange.index, keyChange.key, fullRep.editingIndex);
                }
                if (fullRep.editingIndex >= 0) {
                    fullRep.modelUpdated(fullRep.editingIndex, entry);
                } else {
                    fullRep.modelAdded(entry);
                }
                fullRep.editingIndex = -1;
                modelForm.reset();
                modelForm.visible = false;
            }
            onCancelRequested: {
                fullRep.editingIndex = -1;
                modelForm.reset();
                modelForm.visible = false;
            }
        }

        // ---------------- model list ----------------
        ListView {
            id: modelList
            visible: !modelForm.visible
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: fullRep.models

            delegate: ModelRow {
                required property var modelData
                required property int index

                width: modelList.width
                entry: modelData
                state: fullRep.stateOf(modelData.name)
                detail: (fullRep.statuses[modelData.name] || {}).detail || ""
                lastChecked: (fullRep.statuses[modelData.name] || {}).lastChecked || ""

                onNotifyToggled: function(value) { fullRep.notifyToggled(index, value) }
                onOpenRequested: fullRep.detailName = modelData.name
                onCheckRequested: fullRep.checkModelRequested(modelData.name)
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                visible: modelList.count === 0
                text: i18n("No models yet.\nClick Add to add one.")
                horizontalAlignment: Text.AlignHCenter
                opacity: 0.6
            }
        }
    }

    // ---------------- detail page (click a model) ----------------
    ModelDetail {
        anchors.fill: parent
        anchors.margins: 10
        visible: fullRep.detailName !== "" && !fullRep.keysOpen

        entry: fullRep.entryByName(fullRep.detailName) || ({})
        modelState: fullRep.stateOf(fullRep.detailName)
        detail: (fullRep.statuses[fullRep.detailName] || {}).detail || ""
        lastChecked: (fullRep.statuses[fullRep.detailName] || {}).lastChecked || ""
        history: fullRep.history[fullRep.detailName] || []

        onBackRequested: fullRep.detailName = ""
        onCheckRequested: fullRep.checkModelRequested(fullRep.detailName)
        // the edit form lives on the list page: go back there and open it
        onEditRequested: {
            var i = fullRep.indexOfName(fullRep.detailName);
            fullRep.detailName = "";
            if (i >= 0) fullRep.editModel(i);
        }
        onRemoveRequested: {
            var j = fullRep.indexOfName(fullRep.detailName);
            if (j >= 0) fullRep.modelRemoved(j);   // the page closes itself when the model is gone
        }
    }

    // ---------------- saved API keys page ----------------
    KeysPage {
        anchors.fill: parent
        anchors.margins: 10
        visible: fullRep.keysOpen

        keys: fullRep.savedKeys
        models: fullRep.models

        onBackRequested: fullRep.keysOpen = false
        onKeyAdded: function(entry) { fullRep.keyAdded(entry) }
        onKeyUpdated: function(index, entry) { fullRep.keyUpdated(index, entry, -1) }
        onKeyRemoved: function(index) { fullRep.keyRemoved(index) }
    }
}
