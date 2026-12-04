.pragma library

// Pure notification logic (unit-tested in tests/qml/tst_notifs.qml): history
// records, grouping, capping, (de)serialization, timeout and DND policy.
//
// A record is plain data, safe to persist (no images, no live objects):
//   {key, id, app, icon, summary, body, urgency: "low"|"normal"|"critical",
//    time (epoch ms), actions: [{id, label}]}
// `key` is unique across sessions (notification ids restart with the server).

const URGENCIES = ["low", "normal", "critical"];

function urgencyName(u) {
    if (typeof u === "string")
        return URGENCIES.indexOf(u) >= 0 ? u : "normal";
    return URGENCIES[u] || "normal";
}

// StyledText would fetch <img src>, so images in bodies are dropped.
function sanitizeBody(body) {
    return String(body || "").replace(/<img\b[^>]*>/gi, "");
}

// Plain fields of a Notification (or a fake in tests) -> record.
function record(n, now) {
    const actions = [];
    for (const a of (n.actions || []))
        if (a && a.identifier !== undefined)
            actions.push({
                id: String(a.identifier),
                label: String(a.text || a.identifier)
            });
    return {
        key: now + "-" + n.id,
        id: n.id,
        app: String(n.appName || "") || "unknown",
        icon: String(n.appIcon || ""),
        summary: String(n.summary || ""),
        body: sanitizeBody(n.body),
        urgency: urgencyName(n.urgency),
        time: now,
        actions: actions
    };
}

function isRecord(r) {
    return r !== null && typeof r === "object" && typeof r.key === "string" && typeof r.app === "string" && typeof r.time === "number";
}

// Newest first, at most `limit`.
function add(list, rec, limit) {
    return [rec].concat(list.filter(r => r.key !== rec.key)).slice(0, Math.max(0, limit));
}

function remove(list, key) {
    return list.filter(r => r.key !== key);
}

function removeApp(list, app) {
    return list.filter(r => r.app !== app);
}

// Display order: groups by app, the group with the newest notification first;
// newest first inside a group. Returns the flat record list in that order.
function ordered(list) {
    const groups = [];
    const byApp = {};
    for (const r of list.slice().sort((a, b) => b.time - a.time)) {
        if (!byApp[r.app]) {
            byApp[r.app] = [];
            groups.push(byApp[r.app]);
        }
        byApp[r.app].push(r);
    }
    return [].concat.apply([], groups);
}

function groupCount(list, app) {
    return list.filter(r => r.app === app).length;
}

function serialize(list) {
    return JSON.stringify({
        version: 1,
        history: list.map(r => ({
                key: r.key,
                id: r.id,
                app: r.app,
                icon: r.icon,
                summary: r.summary,
                body: r.body,
                urgency: r.urgency,
                time: r.time,
                actions: r.actions
            }))
    }) + "\n";
}

// Tolerant: bad JSON or bad entries give fewer records, never a throw.
function parse(text, limit) {
    let data = null;
    try {
        data = JSON.parse(text || "{}");
    } catch (e) {
        return [];
    }
    const list = data && Array.isArray(data.history) ? data.history : [];
    return list.filter(isRecord).map(r => ({
                key: r.key,
                id: r.id,
                app: r.app,
                icon: typeof r.icon === "string" ? r.icon : "",
                summary: String(r.summary || ""),
                body: sanitizeBody(r.body),
                urgency: urgencyName(r.urgency),
                time: r.time,
                actions: Array.isArray(r.actions) ? r.actions.filter(a => a && typeof a.id === "string").map(a => ({
                            id: a.id,
                            label: String(a.label || a.id)
                        })) : []
            })).sort((a, b) => b.time - a.time).slice(0, Math.max(0, limit));
}

// Popup lifetime in ms; 0 = sticky. Critical is always sticky; otherwise an
// explicit positive expire timeout from the app wins over the configured one
// (freedesktop: -1 = server default; 0 = never, which we treat as default too,
// since apps send it carelessly).
function timeoutFor(urgency, expireTimeout, cfg) {
    const u = urgencyName(urgency);
    if (u === "critical")
        return 0;
    if (expireTimeout > 0)
        return expireTimeout;
    return u === "low" ? cfg.low : cfg.normal;
}

// One expiry tick: popups = [{key, left}] (left ms; 0 = sticky). Returns
// {left: [...], expired: [keys]}; nothing counts down while paused.
function tick(popups, elapsed, paused) {
    if (paused)
        return {
            left: popups,
            expired: []
        };
    const left = [];
    const expired = [];
    for (const p of popups) {
        if (p.left <= 0)
            left.push(p);
        else if (p.left - elapsed <= 0)
            expired.push(p.key);
        else
            left.push({
                key: p.key,
                left: p.left - elapsed
            });
    }
    return {
        left: left,
        expired: expired
    };
}

function shouldPopup(urgency, dnd) {
    return !dnd || urgencyName(urgency) === "critical";
}

// Default action: the one with id "default", else none (the card itself).
function defaultAction(rec) {
    const a = (rec.actions || []).find(x => x.id === "default");
    return a ? a.id : "";
}

// Buttons shown on a card: every action except "default".
function buttons(rec) {
    return (rec.actions || []).filter(a => a.id !== "default");
}

function clamp(i, n) {
    return n <= 0 ? 0 : Math.max(0, Math.min(n - 1, i));
}

function ago(time, now) {
    const s = Math.max(0, Math.floor((now - time) / 1000));
    if (s < 60)
        return "now";
    if (s < 3600)
        return Math.floor(s / 60) + "m";
    if (s < 86400)
        return Math.floor(s / 3600) + "h";
    return Math.floor(s / 86400) + "d";
}
