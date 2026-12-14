.pragma library

// Pure helpers shared by every QML file in this widget.
// Nothing in here may touch QML objects: a .pragma library has no access
// to the component scope, only to plain JS.

function stateColor(state) {
    if (state === "active") return "#2ecc71";
    if (state === "ratelimited") return "#f39c12";
    if (state === "checking") return "#3498db";
    if (state === "quota" || state === "badkey" || state === "error") return "#e74c3c";
    return "#7f8c8d";
}

function stateLabel(state) {
    if (state === "active") return "Working";
    if (state === "ratelimited") return "High demand";
    if (state === "quota") return "Quota limit reached";
    if (state === "checking") return "Checking...";
    if (state === "badkey") return "Unavailable (bad API key)";
    if (state === "error") return "Unavailable";
    return "Not checked yet";
}

// One Breeze icon per state. A filled dot in a panel reads as a
// "recording" indicator, so the panel and the model rows use real icons.
function stateIcon(state) {
    if (state === "quota" || state === "badkey" || state === "error") return "dialog-error";
    if (state === "ratelimited") return "dialog-warning";
    if (state === "checking") return "view-refresh";
    if (state === "active") return "dialog-positive";
    return "dialog-question";
}

function isFlagged(state) {
    return state === "quota" || state === "badkey" ||
           state === "error" || state === "ratelimited";
}

// Worst of a plain array of state strings, for the compact representation.
function worstState(states) {
    if (!states || states.length === 0) return "unknown";
    var rank = { "active": 0, "checking": 1, "unknown": 2,
                 "ratelimited": 3, "quota": 4, "badkey": 4, "error": 4 };
    var worst = "active";
    for (var i = 0; i < states.length; i++) {
        var s = states[i];
        var r = (rank[s] === undefined) ? 2 : rank[s];
        var rw = (rank[worst] === undefined) ? 0 : rank[worst];
        if (r > rw) worst = s;
    }
    return worst;
}

function summarize(states) {
    var active = 0, limited = 0, down = 0;
    for (var i = 0; i < (states ? states.length : 0); i++) {
        var s = states[i];
        if (s === "active") active++;
        else if (s === "ratelimited") limited++;
        else if (s === "quota" || s === "badkey" || s === "error") down++;
    }
    return active + " working, " + limited + " high demand, " + down + " unavailable";
}

function looksLikeQuota(text) {
    var t = String(text).toLowerCase();
    return t.indexOf("quota") !== -1 || t.indexOf("billing") !== -1 ||
           t.indexOf("credit") !== -1 || t.indexOf("resource_exhausted") !== -1 ||
           t.indexOf("exceeded your current") !== -1;
}

function looksLikeRate(text) {
    var t = String(text).toLowerCase();
    return t.indexOf("rate") !== -1 || t.indexOf("per minute") !== -1 ||
           t.indexOf("too many") !== -1;
}

// Turn a raw error body ({"error":{"code":400,"message":"..."}} or plain
// text) into one short human-readable sentence: no JSON, no braces.
function cleanMessage(raw) {
    var t = (raw === undefined || raw === null) ? "" : String(raw);
    try {
        var j = JSON.parse(t);
        if (j && j.error) {
            t = (typeof j.error === "string") ? j.error : (j.error.message || "");
        } else if (j && j.message) {
            t = j.message;
        } else if (j && typeof j === "object") {
            t = "";
        }
    } catch (e) {
        // not JSON: use the text as it is
    }
    t = t.replace(/\s+/g, " ").replace(/^[\s*\-]+/, "").trim();
    if (/unexpected model name/i.test(t))
        return "Invalid model ID - use the API id (e.g. gemini-2.0-flash), not the display name";
    if (t.length > 160) t = t.substring(0, 157) + "...";
    return t;
}

// "Please retry in 12h21m15.73915391s" / "retryDelay": "44715s" -> "12h21m"
function retryHint(text) {
    var t = String(text);
    var h = 0, mi = 0, s = 0, ok = false;
    var m = /retry in (?:([0-9]+)h)?(?:([0-9]+)m)?(?:([0-9.]+)s)?/i.exec(t);
    if (m) {
        if (m[1]) { h = parseInt(m[1]); ok = true; }
        if (m[2]) { mi = parseInt(m[2]); ok = true; }
        if (m[3]) { s = Math.round(parseFloat(m[3])); ok = true; }
    }
    if (!ok) {
        var m2 = /"retryDelay"\s*:\s*"([0-9.]+)s"/.exec(t);
        if (!m2) return "";
        var secs = Math.round(parseFloat(m2[1]));
        h = Math.floor(secs / 3600);
        mi = Math.floor((secs % 3600) / 60);
        s = secs % 60;
    }
    if (h > 0) return h + "h" + (mi > 0 ? mi + "m" : "");
    if (mi > 0) return mi + "m";
    return s + "s";
}

// ---------------- check history (the per-model bar) ----------------

// Add one finished check to a model's history, keeping only the newest
// maxEntries. Returns a NEW array so QML bindings notice the change.
function appendHistory(list, state, now, maxEntries) {
    var out = (list || []).slice();
    out.push({ t: now, s: state });
    if (out.length > maxEntries) out = out.slice(out.length - maxEntries);
    return out;
}

// The newest `count` checks, oldest first (left to right on the bar).
function recentChecks(list, count) {
    var src = list || [];
    return src.length > count ? src.slice(src.length - count) : src.slice();
}

// Share of checks that came back "active", 0-100, or -1 with no data.
function uptimePercent(list) {
    if (!list || list.length === 0) return -1;
    var ok = 0;
    for (var i = 0; i < list.length; i++) if (list[i].s === "active") ok++;
    return Math.round(ok * 100 / list.length);
}

// Checks per state for the detail page: working / high demand / the rest.
function historyCounts(list) {
    var c = { active: 0, ratelimited: 0, down: 0, total: 0 };
    for (var i = 0; i < (list ? list.length : 0); i++) {
        var s = list[i].s;
        if (s === "active") c.active++;
        else if (s === "ratelimited") c.ratelimited++;
        else if (s === "quota" || s === "badkey" || s === "error") c.down++;
        c.total++;
    }
    return c;
}

// Provider says it is overloaded (Gemini answers HTTP 503 "experiencing high
// demand"): temporary, so it counts as "high demand", not as an outage.
function looksLikeDemand(text) {
    var t = String(text).toLowerCase();
    return t.indexOf("high demand") !== -1 || t.indexOf("overloaded") !== -1 ||
           t.indexOf("at capacity") !== -1;
}

// Seconds from a status detail such as "Quota exceeded - retry in 20h7m"
// (see retryHint). Returns 0 when the detail has no retry hint.
function retrySeconds(detail) {
    var m = /retry in ((?:[0-9]+h)?(?:[0-9]+m)?(?:[0-9]+s)?)/i.exec(String(detail || ""));
    if (!m || !m[1]) return 0;
    var h = /([0-9]+)h/.exec(m[1]), mi = /([0-9]+)m/.exec(m[1]), sc = /([0-9]+)s/.exec(m[1]);
    return (h ? parseInt(h[1]) * 3600 : 0) + (mi ? parseInt(mi[1]) * 60 : 0) +
           (sc ? parseInt(sc[1]) : 0);
}

// Smallest-possible thinking config for a Gemini ping, so the check does not
// wait for the model to reason. Returns null when the model family does not
// accept thinkingConfig (sending it would answer HTTP 400). Model ids change
// often: checkModel() retries without it if the API rejects it anyway.
function pingThinkingConfig(modelId) {
    var id = String(modelId || "").toLowerCase();
    if (/gemini-2\.5-pro/.test(id)) return { thinkingBudget: 128 };  // Pro cannot go to 0
    if (/gemini-2\.5/.test(id))     return { thinkingBudget: 0 };    // Flash / Flash-Lite
    if (/gemini-3/.test(id))         return { thinkingLevel: "low" };
    return null;                                                      // 2.0 and older
}

// True when a 400 body is the API refusing the thinkingConfig field.
function rejectsThinking(text) {
    return /thinking/i.test(String(text));
}
