/*
 * "API keys" page: save a key once under a name and a type (Gemini or
 * OpenAI-compatible), then pick it from the model form instead of retyping.
 * Owns no state; the parent persists via keyAdded / keyUpdated / keyRemoved.
 */
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: page

    property var keys: []        // [{name, provider, baseUrl, apiKey}]
    property var models: []      // only used to show which keys are in use
    property int editingIndex: -1
    property string errorText: ""

    readonly property string geminiUrl: "https://generativelanguage.googleapis.com"
    readonly property string provider: typeBox.currentIndex === 1 ? "gemini" : "openai"

    signal backRequested()
    signal keyAdded(var entry)
    signal keyUpdated(int index, var entry)
    signal keyRemoved(int index)

    function usedBy(name) {
        var n = 0;
        for (var i = 0; i < models.length; i++)
            if (models[i].keyName === name) n++;
        return n;
    }

    // names of the models that use the saved key `name`
    function modelsUsing(name) {
        var out = [];
        for (var i = 0; i < models.length; i++)
            if (models[i].keyName === name) out.push(models[i].name);
        return out;
    }

    // icon of the first model using the saved key `name` that has one,
    // otherwise a generic key icon
    function iconFor(name) {
        for (var i = 0; i < models.length; i++)
            if (models[i].keyName === name && models[i].icon) return models[i].icon;
        return "dialog-password";
    }

    function maskKey(k) {
        if (!k) return i18n("(empty)");
        return k.length <= 8 ? "••••" : "••••" + k.slice(-4);
    }

    function nameTaken(name, ignoreIndex) {
        var n = name.toLowerCase();
        for (var i = 0; i < keys.length; i++)
            if (i !== ignoreIndex && String(keys[i].name).toLowerCase() === n) return true;
        return false;
    }

    function openForm(index) {
        editingIndex = index;
        errorText = "";
        formReveal.checked = false;
        if (index >= 0) {
            var k = keys[index];
            typeBox.currentIndex = (k.provider === "gemini") ? 1 : 0;
            nameField.text = k.name || "";
            urlField.text = k.baseUrl || "";
            keyField.text = k.apiKey || "";
        } else {
            typeBox.currentIndex = 0;
            nameField.text = "";
            urlField.text = "";
            keyField.text = "";
        }
        form.visible = true;
    }

    function closeForm() {
        form.visible = false;
        editingIndex = -1;
        errorText = "";
    }

    function save() {
        var name = nameField.text.trim();
        var apiKey = keyField.text.trim();
        if (name === "") { errorText = i18n("Give the key a name."); return; }
        if (nameTaken(name, editingIndex)) { errorText = i18n("A key with this name already exists."); return; }
        if (apiKey === "") { errorText = i18n("Paste the API key."); return; }
        var entry = {
            name: name,
            provider: provider,
            baseUrl: urlField.text.trim(),
            apiKey: apiKey
        };
        if (editingIndex >= 0) page.keyUpdated(editingIndex, entry);
        else page.keyAdded(entry);
        closeForm();
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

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
                icon.name: "list-add"
                text: i18n("Add key")
                onClicked: page.openForm(-1)
            }
        }

        // ---------------- add / edit form ----------------
        Rectangle {
            id: form
            visible: false
            Layout.fillWidth: true
            color: Qt.rgba(0.5, 0.5, 0.5, 0.15)
            radius: 6
            implicitHeight: formGrid.implicitHeight + 16

            GridLayout {
                id: formGrid
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                columns: 2
                columnSpacing: 8
                rowSpacing: 6

                PlasmaComponents.Label {
                    Layout.columnSpan: 2
                    text: page.editingIndex >= 0 ? i18n("Editing key") : i18n("New key")
                    font.bold: true
                }

                PlasmaComponents.Label { text: i18n("Type") }
                QQC2.ComboBox {
                    id: typeBox
                    Layout.fillWidth: true
                    textRole: "text"
                    model: [
                        { text: i18n("OpenAI-compatible"), value: "openai" },
                        { text: i18n("Google Gemini"), value: "gemini" }
                    ]
                    onActivated: function(index) {
                        var prev = urlField.text;
                        if (index === 1) {
                            if (prev === "") urlField.text = page.geminiUrl;
                        } else if (prev === page.geminiUrl) {
                            urlField.text = "";
                        }
                    }
                }

                PlasmaComponents.Label { text: i18n("Name") }
                QQC2.TextField {
                    id: nameField
                    Layout.fillWidth: true
                    placeholderText: i18n("e.g. Personal Gemini")
                }

                PlasmaComponents.Label { text: i18n("Base URL") }
                QQC2.TextField {
                    id: urlField
                    Layout.fillWidth: true
                    placeholderText: page.provider === "gemini" ? page.geminiUrl : i18n("Optional, e.g. https://api.openai.com")
                }

                PlasmaComponents.Label { text: i18n("API key") }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    QQC2.TextField {
                        id: keyField
                        Layout.fillWidth: true
                        echoMode: formReveal.checked ? TextInput.Normal : TextInput.Password
                        placeholderText: page.provider === "gemini" ? "AIza..." : "sk-..."
                    }
                    PlasmaComponents.ToolButton {
                        id: formReveal
                        checkable: true
                        icon.name: checked ? "password-show-off" : "password-show-on"
                        QQC2.ToolTip.text: checked ? i18n("Hide key") : i18n("Show key")
                        QQC2.ToolTip.visible: hovered
                    }
                }

                PlasmaComponents.Label {
                    Layout.columnSpan: 2
                    visible: page.errorText !== ""
                    text: page.errorText
                    color: Kirigami.Theme.negativeTextColor
                    font.pointSize: 8
                    wrapMode: Text.Wrap
                }

                Item { Layout.fillWidth: true }
                RowLayout {
                    PlasmaComponents.Button {
                        text: page.editingIndex >= 0 ? i18n("Update") : i18n("Save")
                        onClicked: page.save()
                    }
                    PlasmaComponents.Button {
                        text: i18n("Cancel")
                        onClicked: page.closeForm()
                    }
                }
            }
        }

        // ---------------- saved keys ----------------
        ListView {
            id: keyList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: page.keys

            delegate: Rectangle {
                id: item
                required property var modelData
                required property int index
                property bool revealed: false

                width: keyList.width
                height: rowCol.implicitHeight + 14
                radius: 6
                color: Qt.rgba(0.5, 0.5, 0.5, 0.12)

                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 8; topMargin: 6; bottomMargin: 6 }
                    spacing: 8

                    Kirigami.Icon {
                        source: page.iconFor(item.modelData.name)
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                        Layout.alignment: Qt.AlignVCenter
                    }

                    ColumnLayout {
                        id: rowCol
                        Layout.fillWidth: true
                        spacing: 0

                        PlasmaComponents.Label {
                            text: item.modelData.name || "?"
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        PlasmaComponents.Label {
                            readonly property int uses: page.usedBy(item.modelData.name)
                            text: (item.modelData.provider === "gemini" ? "Gemini" : "OpenAI-compatible") +
                                  " | " + (item.revealed ? (item.modelData.apiKey || i18n("(empty)"))
                                                      : page.maskKey(item.modelData.apiKey)) +
                                  (uses > 0 ? " | " + i18np("used by %1 model", "used by %1 models", uses) : "")
                            font.pointSize: 8
                            opacity: 0.8
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        PlasmaComponents.Label {
                            readonly property var names: page.modelsUsing(item.modelData.name)
                            text: names.length > 0 ? i18n("Models: %1", names.join(", "))
                                                   : i18n("Not used by any model")
                            font.pointSize: 8
                            opacity: 0.8
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }

                    PlasmaComponents.ToolButton {
                        icon.name: item.revealed ? "password-show-off" : "password-show-on"
                        onClicked: item.revealed = !item.revealed
                        QQC2.ToolTip.text: item.revealed ? i18n("Hide key") : i18n("Show key")
                        QQC2.ToolTip.visible: hovered
                    }
                    PlasmaComponents.ToolButton {
                        icon.name: "document-edit"
                        onClicked: page.openForm(item.index)
                        QQC2.ToolTip.text: i18n("Edit")
                        QQC2.ToolTip.visible: hovered
                    }
                    PlasmaComponents.ToolButton {
                        icon.name: "edit-delete"
                        onClicked: page.keyRemoved(item.index)
                        QQC2.ToolTip.text: i18n("Delete")
                        QQC2.ToolTip.visible: hovered
                    }
                }
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                visible: keyList.count === 0
                text: i18n("No saved keys yet.\nClick Add key to save one.")
                horizontalAlignment: Text.AlignHCenter
                opacity: 0.6
            }
        }
    }
}
