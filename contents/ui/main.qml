/*
 * AI Model Status - Plasma 6 widget (main entry point)
 *
 * This file owns ALL state and persistence:
 *   - the model list (Plasmoid.configuration.models, JSON)
 *   - the last known statuses (Plasmoid.configuration.statusCache, JSON)
 *   - the HTTP checks against each provider
 *
 * The two representations (CompactRepresentation.qml / FullRepresentation.qml)
 * are pure views: they get `models` + `statuses` and emit requests back here.
 *
 * Model object: { name, provider: "openai"|"gemini", baseUrl, modelId,
 *                apiKey (own key) OR keyName (a saved key), icon (optional),
 *                autoCheck (optional, default true: include in timed checks),
 *                notify (optional, default false: desktop notification when the
 *                state changes; only honoured while autoCheck is on) }
 * Saved key:    { name, provider, baseUrl (optional), apiKey }
 * State:        unknown | checking | active | ratelimited | quota | badkey | error
 */
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.notification
import "status.js" as Status

PlasmoidItem {
    id: root

    // icon chosen in the settings (empty = default status icon)
    readonly property string customIcon:
        Plasmoid.configuration.useCustomIcon ? (Plasmoid.configuration.customIcon || "") : ""
    // default widget icon: the robot shipped in contents/images
    Plasmoid.icon: customIcon !== "" ? customIcon
                                     : Qt.resolvedUrl("../images/robot.svg").toString()

    property string modelsJson: Plasmoid.configuration.models
    property string savedKeysJson: Plasmoid.configuration.savedKeys
    property var models: []
    property var savedKeys: []
    property var statuses: ({})
    property var history: ({})   // {name: [{t, s}]}
    property var lastFinal: ({}) // {name: last finished state}, for change detection
    // Model ids the API refused thinkingConfig for, so the
    // fast ping is not retried (and the 400 not repeated) on every check.
    property var thinkingRejected: ({})

    onModelsJsonChanged: reloadModels()
    onSavedKeysJsonChanged: reloadKeys()

    Component.onCompleted: {
        reloadModels();
        reloadKeys();
        // Restore last known statuses so the panel shows the real icon
        // straight away instead of "not checked yet".
        try {
            statuses = JSON.parse(Plasmoid.configuration.statusCache || "{}");
        } catch (e) {
            statuses = {};
        }
        try {
            history = JSON.parse(Plasmoid.configuration.history || "{}");
        } catch (e2) {
            history = {};
        }
        // seed change detection so the first check after a restart does not notify
        for (var hn in history) {
            var hl = history[hn];
            if (hl && hl.length > 0) lastFinal[hn] = hl[hl.length - 1].s;
        }
        if (models.length > 0) {
            checkAuto();
        }
    }

    // ---------------- persistence ----------------
    function reloadModels() {
        try {
            models = JSON.parse(modelsJson || "[]");
        } catch (e) {
            models = [];
        }
    }

    function reloadKeys() {
        try {
            savedKeys = JSON.parse(savedKeysJson || "[]");
        } catch (e) {
            savedKeys = [];
        }
    }

    function saveKeys() {
        Plasmoid.configuration.savedKeys = JSON.stringify(savedKeys);
    }

    // The key a model really uses: the saved key it points to, or its own.
    // A model whose saved key was deleted has no key (shows as bad key).
    function keyFor(m) {
        if (m.keyName) {
            for (var i = 0; i < savedKeys.length; i++)
                if (savedKeys[i].name === m.keyName) return savedKeys[i].apiKey || "";
            return "";
        }
        return m.apiKey || "";
    }

    function checkEntry(m) {
        checkModel(m.name, m.provider || "openai", m.baseUrl, m.modelId, keyFor(m));
    }

    function saveModels() {
        Plasmoid.configuration.models = JSON.stringify(models);
    }

    function persistStatuses() {
        Plasmoid.configuration.statusCache = JSON.stringify(statuses);
    }

    function persistHistory() {
        Plasmoid.configuration.history = JSON.stringify(history);
    }

    // one entry per FINISHED check ("checking" is only a transient state)
    function recordHistory(name, state) {
        var h = Object.assign({}, history);
        h[name] = Status.appendHistory(h[name], state, Date.now(), 200);
        history = h;
        persistHistory();
    }

    // ---------------- notifications ----------------
    Component {
        id: notifComp
        Notification {
            componentName: "plasma_workspace"
            eventId: "notification"
            onClosed: destroy()
        }
    }

    function category(state) {
        if (state === "active") return "up";
        if (state === "ratelimited") return "demand";
        if (state === "quota" || state === "badkey" || state === "error") return "down";
        return "";
    }

    function entryNamed(name) {
        for (var i = 0; i < models.length; i++)
            if (models[i].name === name) return models[i];
        return null;
    }

    // Notify when a finished check moved the model to a different group
    // (working / high demand / down). Needs a previous result, and the
    // model must have notifications on AND auto-check on.
    function maybeNotify(name, state, detail) {
        var prev = lastFinal[name];
        lastFinal[name] = state;
        var e = entryNamed(name);
        if (!e || e.notify !== true || e.autoCheck === false) return;
        var was = category(prev);
        var now = category(state);
        if (was === "" || now === "" || was === now) return;

        var title, body, icon;
        if (now === "up") {
            title = i18n("%1 is back up", name);
            body = i18n("It is working again.");
            icon = "dialog-positive";
        } else if (now === "demand") {
            title = i18n("%1 is under high demand", name);
            body = detail || i18n("The provider is busy; it may be slow or fail.");
            icon = "dialog-warning";
        } else {
            title = i18n("%1 is down", name);
            body = detail || i18n("The check failed.");
            icon = "dialog-error";
        }
        var n = notifComp.createObject(root, { title: title, text: body, iconName: icon });
        if (n) n.sendEvent();
    }

    function setStatus(name, state, detail) {
        var s = Object.assign({}, statuses);
        s[name] = {
            state: state,
            detail: detail || "",
            lastChecked: new Date().toLocaleTimeString(Qt.locale(), "HH:mm")
        };
        statuses = s;
        persistStatuses();
        if (state !== "checking") {
            recordHistory(name, state);
            maybeNotify(name, state, detail);
        }
    }

    // ---------------- model mutations (called by the popup) ----------------
    function addModel(entry) {
        models = models.concat([entry]);
        saveModels();
        checkEntry(entry);
    }

    function updateModel(index, entry) {
        if (index < 0 || index >= models.length) return;
        var arr = models.slice();
        arr[index] = entry;
        models = arr;
        saveModels();
        checkEntry(entry);
    }

    // bell click: flip notifications for one model without re-checking it
    function setNotify(index, value) {
        if (index < 0 || index >= models.length) return;
        var arr = models.slice();
        arr[index] = Object.assign({}, arr[index], { notify: value });
        models = arr;
        saveModels();
    }

    function removeModel(index) {
        if (index < 0 || index >= models.length) return;
        var arr = models.slice();
        var removed = arr.splice(index, 1)[0];
        models = arr;
        saveModels();
        if (removed && history[removed.name] !== undefined) {
            var h = Object.assign({}, history);
            delete h[removed.name];
            history = h;
            persistHistory();
        }
    }

    // ---------------- saved key mutations (called by the keys page) ----------------
    function addKey(entry) {
        savedKeys = savedKeys.concat([entry]);
        saveKeys();
    }

    // exceptIndex: a model the caller is about to save and check itself
    function updateKey(index, entry, exceptIndex) {
        if (index < 0 || index >= savedKeys.length) return;
        var oldName = savedKeys[index].name;
        var arr = savedKeys.slice();
        arr[index] = entry;
        savedKeys = arr;
        saveKeys();

        // models follow a renamed key
        if (oldName !== entry.name) {
            var ms = models.slice();
            for (var i = 0; i < ms.length; i++) {
                if (ms[i].keyName === oldName)
                    ms[i] = Object.assign({}, ms[i], { keyName: entry.name });
            }
            models = ms;
            saveModels();
        }
        // re-check every model that uses this key
        for (var j = 0; j < models.length; j++)
            if (j !== exceptIndex && models[j].keyName === entry.name) checkEntry(models[j]);
    }

    function removeKey(index) {
        if (index < 0 || index >= savedKeys.length) return;
        var arr = savedKeys.slice();
        arr.splice(index, 1);
        savedKeys = arr;
        saveKeys();
    }

    function checkModelByName(name) {
        for (var i = 0; i < models.length; i++) {
            if (models[i].name === name) {
                checkEntry(models[i]);
                return;
            }
        }
    }

    // ---------------- checking ----------------
    function checkModel(name, provider, baseUrl, modelId, apiKey, noThinking) {
        setStatus(name, "checking", "");

        var isGemini = (provider === "gemini");
        var url, body;
        var thinkCfg = null;
        if (isGemini && !noThinking && !thinkingRejected[modelId])
            thinkCfg = Status.pingThinkingConfig(modelId);
        var xhr = new XMLHttpRequest();

        // People paste the base URL with or without the API version suffix
        // ("https://api.openai.com", ".../v1", ".../v1beta"). Strip it here so
        // the path below is the only place that adds it; otherwise the request
        // goes to /v1/v1/chat/completions and comes back 404.
        var base = String(baseUrl || "").replace(/\/+$/, "");
        base = base.replace(/\/(v1beta|v1)$/i, "");

        xhr.open("POST", isGemini
                ? base + "/v1beta/models/" + modelId + ":generateContent"
                : base + "/v1/chat/completions", true);
        xhr.setRequestHeader("Content-Type", "application/json");
        if (apiKey) {
            if (isGemini) xhr.setRequestHeader("x-goog-api-key", apiKey);
            else xhr.setRequestHeader("Authorization", "Bearer " + apiKey);
        }
        xhr.timeout = 12000;

        function classifyError(code, msg) {
            var hint = Status.retryHint(msg);
            var suffix = hint ? " - retry in " + hint : "";
            if (code === 429 || /RESOURCE_EXHAUSTED/.test(String(msg))) {
                if (Status.looksLikeQuota(msg)) {
                    setStatus(name, "quota", "Quota exceeded" + suffix);
                } else if (Status.looksLikeRate(msg)) {
                    setStatus(name, "ratelimited", "High demand" + suffix);
                } else {
                    setStatus(name, "ratelimited", "HTTP 429" + suffix);
                }
            } else if (code === 401 || code === 403 ||
                       /api_key_invalid|invalid.*key|unauthor/i.test(String(msg))) {
                var am = Status.cleanMessage(msg);
                setStatus(name, "badkey", am ? "Auth error: " + am : "Auth error");
            } else if (code === 404) {
                setStatus(name, "error", "HTTP 404: model or endpoint not found");
            } else if (Number(code) === 503 || Number(code) === 529 || Status.looksLikeDemand(msg)) {
                var dm = Status.cleanMessage(msg);
                setStatus(name, "ratelimited", dm ? dm : "High demand (HTTP " + code + ")");
            } else {
                var cm = Status.cleanMessage(msg);
                setStatus(name, "error", cm ? cm : "HTTP " + code);
            }
        }

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            var text = xhr.responseText || "";

            // The API refused thinkingConfig for this model: remember it and
            // re-ping without it, instead of reporting a false failure.
            if (xhr.status === 400 && thinkCfg && Status.rejectsThinking(text)) {
                var rejected = Object.assign({}, thinkingRejected);
                rejected[modelId] = true;
                thinkingRejected = rejected;
                checkModel(name, provider, baseUrl, modelId, apiKey, true);
                return;
            }

            if (xhr.status === 200) {
                // Some LLM gateways answer 200 OK with an error body
                try {
                    var json = JSON.parse(text);
                    if (json && json.error) {
                        classifyError(json.error.code || json.error.status || "Error",
                                      json.error.message || JSON.stringify(json.error));
                        return;
                    }
                } catch (parseErr) {
                    // plain text / non-JSON OK response
                }
                setStatus(name, "active", "OK");
            } else if (xhr.status === 429) {
                classifyError(429, text);
            } else if (xhr.status === 400 && isGemini && text.indexOf("API_KEY_INVALID") !== -1) {
                setStatus(name, "badkey", "HTTP 400 API key invalid");
            } else if (xhr.status === 401 || xhr.status === 403) {
                setStatus(name, "badkey", "HTTP " + xhr.status);
            } else if (xhr.status === 404) {
                setStatus(name, "error", "HTTP 404: model or endpoint not found");
            } else if (xhr.status === 0) {
                setStatus(name, "error", "Network error / timeout");
            } else {
                classifyError(xhr.status, text);
            }
        };

        if (isGemini) {
            var gc = { maxOutputTokens: 1 };
            if (thinkCfg) gc.thinkingConfig = thinkCfg;
            body = JSON.stringify({
                contents: [{ parts: [{ text: "ping" }] }],
                generationConfig: gc
            });
        } else {
            body = JSON.stringify({
                model: modelId,
                messages: [{ role: "user", content: "ping" }],
                max_tokens: 1
            });
        }

        try { xhr.send(body); } catch (e) { setStatus(name, "error", String(e)); }
    }

    function checkAll() {
        for (var i = 0; i < models.length; i++) {
            checkEntry(models[i]);
        }
    }

    // only the models that have auto-check on (missing flag = on)
    function checkAuto() {
        for (var i = 0; i < models.length; i++) {
            if (models[i].autoCheck !== false) checkEntry(models[i]);
        }
    }

    function hasAutoModels() {
        for (var i = 0; i < models.length; i++)
            if (models[i].autoCheck !== false) return true;
        return false;
    }

    // interval of the automatic checker, in ms (never below 10 seconds so
    // a typo cannot hammer the providers)
    readonly property int refreshMs: {
        var ms;
        if (Plasmoid.configuration.useCustomTimer) {
            var mult = [1000, 60000, 3600000][Plasmoid.configuration.customTimerUnit] || 60000;
            ms = Math.max(1, Plasmoid.configuration.customTimerValue) * mult;
        } else {
            ms = Math.max(1, Plasmoid.configuration.refreshMinutes) * 60000;
        }
        return Math.max(10000, ms);
    }

    Timer {
        interval: root.refreshMs
        running: Plasmoid.configuration.autoRefresh && root.models && root.hasAutoModels()
        repeat: true
        onTriggered: root.checkAuto()
    }

    // ---------------- representations ----------------
    compactRepresentation: CompactRepresentation {
        models: root.models
        statuses: root.statuses
        history: root.history
        customIcon: root.customIcon

        // the popup toggle belongs to the PlasmoidItem, so it is handled
        // here (root is the PlasmoidItem) and not inside the component
        onToggleRequested: {
            console.log("AI Model Status: toggle requested, expanded was " + root.expanded);
            root.expanded = !root.expanded;
        }
    }

    fullRepresentation: FullRepresentation {
        models: root.models
        statuses: root.statuses
        history: root.history
        savedKeys: root.savedKeys
        popupWidth: Plasmoid.configuration.popupWidth
        popupHeight: Plasmoid.configuration.popupHeight

        // the icon picker is a separate window: don't let it close the popup
        onKeepOpenChanged: root.hideOnWindowDeactivate = !keepOpen

        onKeyAdded: function(entry) { root.addKey(entry) }
        onKeyUpdated: function(index, entry, exceptIndex) { root.updateKey(index, entry, exceptIndex) }
        onKeyRemoved: function(index) { root.removeKey(index) }
        onConfigureRequested: {
            root.expanded = false;
            var a = Plasmoid.internalAction("configure");
            if (a) a.trigger();
        }
        onCheckAllRequested: root.checkAll()
        onCheckModelRequested: function(name) { root.checkModelByName(name) }
        onModelAdded: function(entry) { root.addModel(entry) }
        onModelUpdated: function(index, entry) { root.updateModel(index, entry) }
        onModelRemoved: function(index) { root.removeModel(index) }
        onNotifyToggled: function(index, value) { root.setNotify(index, value) }
    }
}
