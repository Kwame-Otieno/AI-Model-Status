/*
 * Add / edit form. Owns no state beyond the field contents; the parent
 * shows/hides it and reacts to the signals.
 *
 * API key section: a dropdown offers "New key..." or any saved key of the
 * selected provider type.
 *   - New key: type the key. Give it a name to save it for reuse; leave the
 *     name empty to keep the key on this model only.
 *   - Saved key: its name and value are shown and can be edited here; the
 *     change applies to every model that uses that key.
 * A model that uses a saved key stores only the key's name.
 * The icon comes from KDE's own icon picker.
 */
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.iconthemes as KIconThemes

Rectangle {
    id: formRoot

    property bool editing: false
    property var savedKeys: []          // [{name, provider, baseUrl, apiKey}]
    property var models: []             // only used to count who uses a key
    property string iconName: ""
    property bool autoCheck: true
    property bool notify: false
    // per-model check interval: 0 = use the global setting
    property int intervalSec: 0
    property bool customInterval: false
    property int customValue: 10
    property int customUnit: 1          // 0 seconds, 1 minutes, 2 hours
    readonly property var intervalPresets: [0, 300, 600, 900, 1800, 3600, 7200, 21600, 43200, 86400]
    property string autoUrl: ""         // last URL filled in from a saved key
    property bool pickerBusy: false
    property string keyError: ""
    property string requiredError: ""   // shown after Save with mandatory fields empty
    property bool confirmDelete: false

    readonly property string geminiUrl: "https://generativelanguage.googleapis.com"
    readonly property string openaiUrl: "https://api.openai.com"

    readonly property string provider: providerBox.currentIndex === 1 ? "gemini" : "openai"
    // saved keys of the selected provider type
    readonly property var providerKeys: {
        var out = [];
        for (var i = 0; i < savedKeys.length; i++)
            if (savedKeys[i].provider === formRoot.provider) out.push(savedKeys[i]);
        return out;
    }
    // dropdown index 0 is "New key...", saved keys follow
    readonly property bool usingSaved: keyChoice.currentIndex > 0 &&
                                       keyChoice.currentIndex <= providerKeys.length
    readonly property var selectedKey: usingSaved ? providerKeys[keyChoice.currentIndex - 1] : null

    // true while the icon picker window is up: the parent keeps the popup
    // from closing when that window takes focus
    readonly property bool pickerOpen: pickerBusy || iconDialog.visible

    signal saveRequested(var entry, var keyChange)
    signal keyDeleteRequested(int index)
    signal cancelRequested()

    // A check box whose text wraps instead of forcing the form wider than
    // the popup (a plain CheckBox never wraps, so a long label made the
    // whole grid overflow and the form needed horizontal scrolling).
    component WrapCheckBox: PlasmaComponents.CheckBox {
        id: wrapCheck
        Layout.fillWidth: true
        contentItem: PlasmaComponents.Label {
            text: wrapCheck.text
            wrapMode: Text.Wrap
            verticalAlignment: Text.AlignVCenter
            leftPadding: wrapCheck.indicator ? wrapCheck.indicator.width + wrapCheck.spacing : 0
        }
    }

    visible: false
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: 100
    Layout.maximumHeight: grid.implicitHeight + 16
    color: Qt.rgba(0.5, 0.5, 0.5, 0.15)
    radius: 6
    implicitHeight: grid.implicitHeight + 16

    function applyPlaceholders(value) {
        urlField.placeholderText = value === "gemini" ? geminiUrl : openaiUrl;
        modelField.placeholderText = value === "gemini" ? "gemini-2.0-flash" : "gpt-4o-mini";
        keyField.placeholderText = value === "gemini" ? "AIza..." : "sk-...";
    }

    function setIcon(name) {
        iconName = name;
        // keep the picker in sync so choosing the same icon again still fires
        try { iconDialog.iconName = name; } catch (e) { }
    }

    function globalKeyIndex(name) {
        for (var i = 0; i < savedKeys.length; i++)
            if (savedKeys[i].name === name) return i;
        return -1;
    }

    function usesOf(name) {
        var n = 0;
        for (var i = 0; i < models.length; i++)
            if (models[i].keyName === name) n++;
        return n;
    }

    // show the selected saved key's name and value, or clear for a new key
    function loadKeyFields() {
        var k = selectedKey;
        keyNameField.text = k ? k.name : "";
        keyField.text = k ? (k.apiKey || "") : "";
        keyError = "";
        confirmDelete = false;
    }

    function selectKey(name) {
        var idx = 0;
        for (var i = 0; i < providerKeys.length; i++) {
            if (providerKeys[i].name === name) { idx = i + 1; break; }
        }
        keyChoice.currentIndex = idx;
        loadKeyFields();
    }

    // a saved key can carry a default base URL: fill it in, but never
    // overwrite a URL the user typed
    function applySavedKeyUrl() {
        var k = selectedKey;
        if (!k || !k.baseUrl) return;
        var t = urlField.text;
        if (t === "" || t === geminiUrl || t === openaiUrl || t === autoUrl) {
            urlField.text = k.baseUrl;
            autoUrl = k.baseUrl;
        }
    }

    // red asterisk after a mandatory field's label
    function req(label) {
        return label + " <font color=\"" + Kirigami.Theme.negativeTextColor + "\">*</font>";
    }

    // names of the mandatory fields that are still empty
    function missingFields() {
        var out = [];
        if (nameField.text.trim() === "") out.push(i18n("Name"));
        if (urlField.text.trim() === "") out.push(i18n("Base URL"));
        if (modelField.text.trim() === "") out.push(i18n("Model ID"));
        if (keyField.text.trim() === "") out.push(i18n("API key"));
        return out;
    }

    // "" when the key fields are fine, otherwise what is wrong
    function keyProblem() {
        var n = keyNameField.text.trim();
        var v = keyField.text.trim();
        if (usingSaved) {
            if (n === "") return i18n("A saved key needs a name.");
            if (v === "") return i18n("A saved key needs the API key.");
        } else {
            if (n === "") return "";    // plain key on this model only
            if (v === "") return i18n("Paste the API key to save it under this name.");
        }
        var self = usingSaved ? globalKeyIndex(selectedKey.name) : -1;
        for (var i = 0; i < savedKeys.length; i++) {
            if (i !== self && String(savedKeys[i].name).toLowerCase() === n.toLowerCase())
                return i18n("A saved key with this name already exists.");
        }
        return "";
    }

    // what to do with the saved keys when the model is saved:
    // null, {op: "add", key} or {op: "update", index, key}
    function keyChange() {
        var n = keyNameField.text.trim();
        var v = keyField.text.trim();
        if (usingSaved) {
            var k = selectedKey;
            if (n === k.name && v === (k.apiKey || "")) return null;
            return {
                op: "update",
                index: globalKeyIndex(k.name),
                key: { name: n, provider: provider, baseUrl: k.baseUrl || "", apiKey: v }
            };
        }
        if (n === "") return null;
        return {
            op: "add",
            key: {
                name: n,
                provider: provider,
                baseUrl: urlField.text.trim() || (provider === "gemini" ? geminiUrl : ""),
                apiKey: v
            }
        };
    }

    function reset() {
        editing = false;
        requiredError = "";
        providerBox.currentIndex = 0;
        nameField.text = "";
        urlField.text = "";
        modelField.text = "";
        keyChoice.currentIndex = 0;
        loadKeyFields();
        autoUrl = "";
        setIcon("");
        autoCheck = true;
        notify = false;
        intervalSec = 0;
        customInterval = false;
        customValue = 10;
        customUnit = 1;
        applyPlaceholders("openai");
    }

    function loadEntry(e) {
        editing = true;
        requiredError = "";
        providerBox.currentIndex = (e.provider === "gemini") ? 1 : 0;
        nameField.text = e.name || "";
        urlField.text = e.baseUrl || "";
        modelField.text = e.modelId || "";
        autoUrl = "";
        selectKey(e.keyName || "");
        if (!usingSaved) {
            // a key typed on the model itself (or a saved key that was deleted)
            keyNameField.text = "";
            keyField.text = e.apiKey || "";
        }
        setIcon(e.icon || "");
        autoCheck = e.autoCheck !== false;
        notify = e.notify === true;
        var sec = Number(e.intervalSec) || 0;
        if (intervalPresets.indexOf(sec) >= 0) {
            intervalSec = sec;
            customInterval = false;
        } else {
            customInterval = true;
            if (sec % 3600 === 0) { customUnit = 2; customValue = sec / 3600; }
            else if (sec % 60 === 0) { customUnit = 1; customValue = sec / 60; }
            else { customUnit = 0; customValue = sec; }
        }
        applyPlaceholders(e.provider === "gemini" ? "gemini" : "openai");
    }

    function currentEntry() {
        var n = keyNameField.text.trim();
        var named = usingSaved || n !== "";
        return {
            name: nameField.text.trim(),
            provider: provider,
            baseUrl: urlField.text.trim() || (provider === "gemini" ? geminiUrl : ""),
            modelId: modelField.text.trim(),
            keyName: named ? n : "",
            apiKey: named ? "" : keyField.text,
            icon: iconName,
            autoCheck: autoCheck,
            // notifications only make sense when the model is auto-checked
            notify: autoCheck && notify,
            // seconds between automatic checks; 0 = global setting (min 10 s)
            intervalSec: customInterval
                ? Math.max(10, customValue * [1, 60, 3600][customUnit])
                : intervalSec
        };
    }

    KIconThemes.IconDialog {
        id: iconDialog
        title: i18n("Choose an icon")
        onIconNameChanged: {
            formRoot.iconName = iconDialog.iconName;
            formRoot.pickerBusy = false;
        }
    }

    // safety net: if the picker is cancelled, stop holding the popup open
    Timer {
        interval: 500
        repeat: true
        running: formRoot.pickerBusy
        onTriggered: if (!iconDialog.visible) formRoot.pickerBusy = false
    }

    // the form is taller than the popup can spare, so it scrolls
    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: grid.implicitHeight + 16
        flickableDirection: Flickable.VerticalFlick   // never scrolls sideways
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // no visible scrollbar: the wheel / touch drag still scrolls

        GridLayout {
            id: grid
            x: 8
            y: 8
            width: flick.width - 22
            columns: 2
            columnSpacing: 8
            rowSpacing: 6

            PlasmaComponents.Label {
                Layout.columnSpan: 2
                text: formRoot.editing ? i18n("Editing model") : i18n("New model")
                font.bold: true
            }

            PlasmaComponents.Label { text: i18n("Provider") }
            QQC2.ComboBox {
                id: providerBox
                Layout.fillWidth: true
                textRole: "text"
                valueRole: "value"
                model: [
                    { text: i18n("OpenAI-compatible"), value: "openai" },
                    { text: i18n("Google Gemini"), value: "gemini" }
                ]
                currentIndex: 0
                onActivated: function(index) {
                    var val = model[index].value;
                    var prev = urlField.text;
                    formRoot.applyPlaceholders(val);
                    // fill the standard Gemini URL, but never overwrite a custom one
                    if (val === "gemini") {
                        if (prev === "" || prev === formRoot.openaiUrl) urlField.text = formRoot.geminiUrl;
                    } else if (prev === formRoot.geminiUrl) {
                        urlField.text = "";
                    }
                    // saved keys belong to one provider type
                    keyChoice.currentIndex = 0;
                    formRoot.loadKeyFields();
                    formRoot.autoUrl = "";
                }
            }

            PlasmaComponents.Label { text: formRoot.req(i18n("Name")); textFormat: Text.StyledText }
            QQC2.TextField {
                id: nameField; Layout.fillWidth: true; placeholderText: "My model"
                onTextEdited: formRoot.requiredError = ""
            }

            PlasmaComponents.Label { text: formRoot.req(i18n("Base URL")); textFormat: Text.StyledText }
            QQC2.TextField {
                id: urlField; Layout.fillWidth: true; placeholderText: "https://api.openai.com"
                onTextEdited: formRoot.requiredError = ""
            }

            PlasmaComponents.Label { text: formRoot.req(i18n("Model ID")); textFormat: Text.StyledText }
            QQC2.TextField {
                id: modelField; Layout.fillWidth: true; placeholderText: "gpt-4o-mini"
                onTextEdited: formRoot.requiredError = ""
            }

            // ---------------- API key ----------------
            PlasmaComponents.Label { text: formRoot.req(i18n("API key")); textFormat: Text.StyledText }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                QQC2.ComboBox {
                    id: keyChoice
                    Layout.fillWidth: true
                    model: {
                        var names = [i18n("New key…")];
                        for (var i = 0; i < formRoot.providerKeys.length; i++)
                            names.push(formRoot.providerKeys[i].name);
                        return names;
                    }
                    onActivated: function(index) {
                        formRoot.loadKeyFields();
                        formRoot.applySavedKeyUrl();
                    }
                }
                PlasmaComponents.ToolButton {
                    visible: formRoot.usingSaved
                    icon.name: "edit-delete"
                    onClicked: formRoot.confirmDelete = true
                    QQC2.ToolTip.text: i18n("Delete this saved key")
                    QQC2.ToolTip.visible: hovered
                }
            }

            PlasmaComponents.Label { text: i18n("Key name") }
            QQC2.TextField {
                id: keyNameField
                Layout.fillWidth: true
                placeholderText: formRoot.usingSaved ? i18n("Key name") : i18n("Optional: name it to save it for reuse")
                onTextEdited: formRoot.keyError = ""
            }

            PlasmaComponents.Label { text: formRoot.req(i18n("Key")); textFormat: Text.StyledText }
            QQC2.TextField {
                id: keyField
                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: "sk-..."
                onTextEdited: { formRoot.keyError = ""; formRoot.requiredError = ""; }
            }

            PlasmaComponents.Label {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                visible: formRoot.usingSaved
                text: i18n("Changes to this key apply to every model that uses it.")
                font.pointSize: 7
                opacity: 0.6
                wrapMode: Text.Wrap
            }

            PlasmaComponents.Label {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                visible: formRoot.keyError !== ""
                text: formRoot.keyError
                color: Kirigami.Theme.negativeTextColor
                font.pointSize: 8
                wrapMode: Text.Wrap
            }

            // delete confirmation for a saved key
            ColumnLayout {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                visible: formRoot.confirmDelete && formRoot.usingSaved
                spacing: 4

                PlasmaComponents.Label {
                    readonly property int uses: formRoot.usingSaved ? formRoot.usesOf(formRoot.selectedKey.name) : 0
                    Layout.fillWidth: true
                    text: (formRoot.usingSaved ? i18n("Delete the saved key “%1”?", formRoot.selectedKey.name) : "") +
                          (uses > 0 ? " " + i18np("%1 model uses it and will lose its key.",
                                                  "%1 models use it and will lose their key.", uses) : "")
                    font.pointSize: 8
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    spacing: 6
                    PlasmaComponents.Button {
                        icon.name: "edit-delete"
                        text: i18n("Delete key")
                        onClicked: {
                            var gi = formRoot.globalKeyIndex(formRoot.selectedKey.name);
                            keyChoice.currentIndex = 0;
                            formRoot.loadKeyFields();
                            formRoot.keyDeleteRequested(gi);
                        }
                    }
                    PlasmaComponents.Button {
                        text: i18n("Keep it")
                        onClicked: formRoot.confirmDelete = false
                    }
                }
            }

            // ---------------- icon ----------------
            PlasmaComponents.Label { text: i18n("Icon") }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                PlasmaComponents.Button {
                    icon.name: formRoot.iconName !== "" ? formRoot.iconName : "preferences-desktop-icons"
                    text: formRoot.iconName !== "" ? formRoot.iconName : i18n("Choose…")
                    onClicked: {
                        formRoot.pickerBusy = true;
                        iconDialog.open();
                    }
                }
                PlasmaComponents.ToolButton {
                    visible: formRoot.iconName !== ""
                    icon.name: "edit-clear"
                    onClicked: formRoot.setIcon("")
                    QQC2.ToolTip.text: i18n("Use the default icon for this type")
                    QQC2.ToolTip.visible: hovered
                }
                Item { Layout.fillWidth: true }
            }

            // ---------------- auto-check ----------------
            PlasmaComponents.Label { text: i18n("Auto-check") }
            WrapCheckBox {
                text: i18n("Check this model automatically")
                checked: formRoot.autoCheck
                onToggled: formRoot.autoCheck = checked
            }

            // ---------------- check interval ----------------
            PlasmaComponents.Label { text: i18n("Check every") }
            QQC2.ComboBox {
                Layout.fillWidth: true
                enabled: formRoot.autoCheck
                model: [
                    i18n("Global setting"), i18n("5 minutes"), i18n("10 minutes"),
                    i18n("15 minutes"), i18n("30 minutes"), i18n("1 hour"),
                    i18n("2 hours"), i18n("6 hours"), i18n("12 hours"),
                    i18n("24 hours"), i18n("Custom…")
                ]
                currentIndex: formRoot.customInterval
                              ? formRoot.intervalPresets.length
                              : Math.max(0, formRoot.intervalPresets.indexOf(formRoot.intervalSec))
                onActivated: function(index) {
                    if (index < formRoot.intervalPresets.length) {
                        formRoot.customInterval = false;
                        formRoot.intervalSec = formRoot.intervalPresets[index];
                    } else {
                        formRoot.customInterval = true;
                    }
                }
            }
            PlasmaComponents.Label {
                visible: formRoot.customInterval && formRoot.autoCheck
                text: i18n("Custom interval")
            }
            RowLayout {
                Layout.fillWidth: true
                visible: formRoot.customInterval && formRoot.autoCheck
                QQC2.SpinBox {
                    Layout.fillWidth: true
                    from: formRoot.customUnit === 0 ? 10 : 1
                    to: 9999
                    editable: true
                    value: formRoot.customValue
                    onValueModified: formRoot.customValue = value
                }
                QQC2.ComboBox {
                    Layout.fillWidth: true
                    model: [i18n("seconds"), i18n("minutes"), i18n("hours")]
                    currentIndex: formRoot.customUnit
                    onActivated: function(index) { formRoot.customUnit = index }
                }
            }

            // ---------------- notifications ----------------
            PlasmaComponents.Label { text: i18n("Notifications") }
            WrapCheckBox {
                text: i18n("Notify when it goes up, down or has high demand")
                enabled: formRoot.autoCheck
                checked: formRoot.notify && formRoot.autoCheck
                onToggled: formRoot.notify = checked
            }
            PlasmaComponents.Label {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                visible: !formRoot.autoCheck
                text: i18n("Turn on Auto-check to enable notifications for this model.")
                font.pointSize: 7
                opacity: 0.6
                wrapMode: Text.Wrap
            }

            // warning after Save with mandatory fields empty
            RowLayout {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                visible: formRoot.requiredError !== ""
                spacing: 6
                Kirigami.Icon {
                    source: "dialog-warning"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: formRoot.requiredError
                    color: Kirigami.Theme.negativeTextColor
                    font.pointSize: 8
                    wrapMode: Text.Wrap
                }
            }

            Item { Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents.Button {
                    text: formRoot.editing ? i18n("Update") : i18n("Save")
                    onClicked: {
                        var missing = formRoot.missingFields();
                        if (missing.length > 0) {
                            formRoot.requiredError = i18n("Please fill in the required fields: %1", missing.join(", "));
                            return;
                        }
                        formRoot.requiredError = "";
                        var problem = formRoot.keyProblem();
                        formRoot.keyError = problem;
                        if (problem !== "") return;
                        var entry = formRoot.currentEntry();
                        if (!entry.name || !entry.baseUrl || !entry.modelId) return;   // safety net
                        formRoot.saveRequested(entry, formRoot.keyChange());
                    }
                }
                PlasmaComponents.Button {
                    text: i18n("Cancel")
                    onClicked: formRoot.cancelRequested()
                }
            }
        }
    }
}
