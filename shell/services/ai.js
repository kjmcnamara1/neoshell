.pragma library

// Pure logic for the Ai service (tests/qml/tst_ai.qml). Parsers never throw:
// they return { error: "<reason>" } on bad input.

const LABELS = {
    claude: "Claude",
    antigravity: "Antigravity",
    opencode: "OpenCode"
};

function parseJson(text) {
    if (!text || !String(text).trim())
        return {
            error: "no output"
        };
    try {
        const v = JSON.parse(text);
        if (v === null || typeof v !== "object" || Array.isArray(v))
            return {
                error: "output is not a JSON object"
            };
        return v;
    } catch (e) {
        return {
            error: "output is not JSON"
        };
    }
}

function finite(x) {
    const n = typeof x === "string" && x.trim() !== "" ? Number(x) : x;
    return typeof n === "number" && isFinite(n) ? n : NaN;
}

function label(id) {
    return LABELS[id] || (id ? id.charAt(0).toUpperCase() + id.slice(1) : "?");
}

// "ok" | "warn" | "urgent" for a percentage used.
function level(percent, warnAt, urgentAt) {
    if (!(percent >= 0))
        return "ok";
    if (percent >= urgentAt)
        return "urgent";
    return percent >= warnAt ? "warn" : "ok";
}

// fetch-usage.sh output → { capturedAt, providers: [...] }. Each provider:
// { id, label, status, ok, plan, stale, source, reason, message, windows:
//   [{ name, percent, resetAt }], percent, window, resetAt } where percent/window/
// resetAt describe the fullest window (percent -1 when there is none). Times
// are epoch seconds (0 = unknown). Only `wanted` provider ids are kept.
function parseQuotas(text, wanted) {
    const v = parseJson(text);
    if (v.error)
        return v;
    const providers = [];
    for (const id of Object.keys(v)) {
        const p = v[id];
        if (id === "captured_at" || p === null || typeof p !== "object" || typeof p.status !== "string")
            continue;
        if (wanted && wanted.indexOf(id) < 0)
            continue;
        const windows = [];
        for (const e of (Array.isArray(p.entries) ? p.entries : [])) {
            const pct = finite(e && e.percentUsed);
            if (!e || typeof e.name !== "string" || isNaN(pct))
                continue;
            const reset = finite(e.resetAt);
            windows.push({
                name: e.name,
                percent: Math.max(0, Math.min(100, pct)),
                resetAt: reset > 0 ? reset : 0
            });
        }
        let top = null;
        for (const w of windows)
            if (top === null || w.percent > top.percent)
                top = w;
        providers.push({
            id: id,
            label: label(id),
            status: p.status,
            ok: p.status === "ok",
            plan: typeof p.plan === "string" ? p.plan : "",
            stale: p.stale === true,
            source: typeof p.source === "string" ? p.source : "",
            reason: typeof p.reason === "string" ? p.reason : "",
            message: typeof p.error === "string" ? p.error : "",
            windows: windows,
            percent: top ? top.percent : -1,
            window: top ? top.name : "",
            resetAt: top ? top.resetAt : 0
        });
    }
    const at = finite(v.captured_at);
    return {
        capturedAt: at > 0 ? at : 0,
        providers: providers
    };
}

// The fullest window across providers with data, or null.
function topQuota(providers, warnAt, urgentAt) {
    let top = null;
    for (const p of providers || [])
        if (p.ok && p.percent >= 0 && (top === null || p.percent > top.percent))
            top = p;
    if (top === null)
        return null;
    return {
        provider: top.id,
        label: top.label,
        window: top.window,
        percent: top.percent,
        resetAt: top.resetAt,
        level: level(top.percent, warnAt, urgentAt)
    };
}

// The quota the bar widget colours by ([ai] barQuota): "default" = the default
// agent's fullest window, falling back to the fullest overall when no default is
// set or it has no quota data; "highest" (or anything else) = fullest overall.
function barQuota(providers, mode, defaultId, warnAt, urgentAt) {
    if (mode === "default" && defaultId) {
        const own = topQuota((providers || []).filter(p => p.id === defaultId), warnAt, urgentAt);
        if (own !== null)
            return own;
    }
    return topQuota(providers, warnAt, urgentAt);
}

const RANK = {
    ok: 0,
    warn: 1,
    urgent: 2
};

// Threshold crossings since the last data. prev: { "<provider>/<window>": level }.
// Returns { levels, events: [{ key, label, window, percent, resetAt, level }] };
// an event fires when a window's level rises, so each crossing notifies once,
// and falling back (a reset) re-arms it.
function crossings(prev, providers, warnAt, urgentAt) {
    const levels = {};
    const events = [];
    for (const p of providers || []) {
        if (!p.ok)
            continue;
        for (const w of p.windows) {
            const key = p.id + "/" + w.name;
            const lv = level(w.percent, warnAt, urgentAt);
            levels[key] = lv;
            const before = (prev && prev[key]) || "ok";
            if (RANK[lv] > RANK[before])
                events.push({
                    key: key,
                    label: p.label,
                    window: w.name,
                    percent: w.percent,
                    resetAt: w.resetAt,
                    level: lv
                });
        }
    }
    // A provider without data this time keeps its levels (no re-notify on recovery).
    for (const k of Object.keys(prev || {}))
        if (!(k in levels))
            levels[k] = prev[k];
    return {
        levels: levels,
        events: events
    };
}

// nsh-ai-stats output → the stats object, or { error }.
function parseStats(text) {
    const v = parseJson(text);
    if (v.error)
        return v;
    if (v.ok !== true)
        return {
            error: typeof v.error === "string" && v.error ? v.error : "stats helper failed"
        };
    if (!v.today || !v.today.tokens)
        return {
            error: "stats output has no totals"
        };
    return v;
}

// 1234 → "1.2k", 25668838 → "25.7M".
function compact(n) {
    const x = finite(n);
    if (isNaN(x))
        return "?";
    const a = Math.abs(x);
    if (a >= 1e9)
        return (x / 1e9).toFixed(a >= 1e10 ? 0 : 1) + "B";
    if (a >= 1e6)
        return (x / 1e6).toFixed(a >= 1e7 ? 0 : 1) + "M";
    if (a >= 1e3)
        return (x / 1e3).toFixed(a >= 1e4 ? 0 : 1) + "k";
    return String(Math.round(x));
}

// Retry delay after `failures` consecutive failures: base·2^(n-1), capped.
function backoff(failures, baseMs, maxMs) {
    return Math.min(maxMs, baseMs * Math.pow(2, Math.max(0, failures - 1)));
}

const ACRONYMS = {
    gpt: "GPT",
    glm: "GLM",
    llm: "LLM"
};

// "claude-sonnet-5-5" → "Sonnet 5.5", "gpt-5-1-codex" → "GPT 5.1 Codex".
function prettyModel(id) {
    const parts = String(id).replace(/^claude-/, "").split("-");
    const out = [];
    for (const p of parts) {
        if (/^\d+$/.test(p) && out.length > 0 && /^\d+(\.\d+)*$/.test(out[out.length - 1]))
            out[out.length - 1] += "." + p;
        else
            out.push(p);
    }
    return out.map(w => ACRONYMS[w] || w.charAt(0).toUpperCase() + w.slice(1)).join(" ");
}

const WEEKDAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

// Short facts about local usage for the Agents popup header, which rotates
// through them: ["Busiest day: Sunday", "5.5M tokens this week", "Mostly Sonnet 5.5", …].
// `stats` is nsh-ai-stats output; every agent counts. Empty without data.
function insights(stats) {
    const agents = stats && stats.agents ? Object.keys(stats.agents).map(k => stats.agents[k]) : [];
    if (agents.length === 0)
        return [];
    const sum = (list, f) => list.reduce((s, x) => s + (finite(f(x)) || 0), 0);
    const out = [];
    const days = {};
    for (const a of agents)
        for (const d of a.daily30 || [])
            days[d.date] = (days[d.date] || 0) + (finite(d.tokens && d.tokens.total) || 0);
    const best = Object.keys(days).sort((a, b) => days[b] - days[a])[0];
    if (best && days[best] > 0) {
        const [y, m, d] = best.split("-").map(Number);
        out.push("Busiest day: " + WEEKDAYS[new Date(y, m - 1, d).getDay()]);
    }
    const week = sum(agents, a => a.d7 && a.d7.tokens && a.d7.tokens.total);
    if (week > 0)
        out.push(compact(week) + " tokens this week");
    const models = {};
    let total = 0;
    for (const a of agents)
        for (const m of a.byModel30 || []) {
            const t = finite(m.tokens && m.tokens.total) || 0;
            models[m.model] = (models[m.model] || 0) + t;
            total += t;
        }
    const top = Object.keys(models).sort((a, b) => models[b] - models[a])[0];
    if (top && total > 0)
        out.push((models[top] / total >= 0.5 ? "Mostly " : "Most used: ") + prettyModel(top));
    const today = sum(agents, a => a.today && a.today.messages);
    if (today > 0)
        out.push(today + " replies today");
    const cost = sum(agents, a => a.d7 && a.d7.cost);
    if (cost > 0)
        out.push("$" + cost.toFixed(2) + " this week");
    return out;
}

// Day indices in a `dates` (daily30) series where a weekly quota window
// reset, for AiPopup divider lines. Each weekly window's resetAt is its next
// reset; earlier resets are that instant stepped back in 7-day steps to ones
// that already happened. A reset is rounded to the nearest day boundary
// (bars are whole days) and the divider sits left of that day's bar; index 0
// has no bar before it, so it is skipped. For antigravity only the Gemini
// buckets count: its "Claude & GPT" buckets reset on their own schedule and
// do not mark the Gemini usage weeks. `nowMs` is injectable for tests.
function weeklyResetDays(windows, dates, providerId, nowMs) {
    const starts = (dates || []).map(s => {
        const p = String(s).split("-").map(Number);
        return p.length === 3 ? new Date(p[0], p[1] - 1, p[2]).getTime() : NaN;
    });
    if (starts.length === 0 || isNaN(starts[0]))
        return [];
    const now = finite(nowMs) > 0 ? finite(nowMs) : Date.now();
    const out = [];
    for (const w of windows || []) {
        if (!w || typeof w.name !== "string" || !/weekly/i.test(w.name))
            continue;
        if (providerId === "antigravity" && !/^Gemini\b/.test(w.name))
            continue;
        const reset = finite(w.resetAt);
        if (!(reset > 0))
            continue;
        const t = new Date(reset * 1000);
        if (isNaN(t.getTime()))
            continue;
        while (t.getTime() > now)
            t.setDate(t.getDate() - 7);
        // Include resets on the day before the chart starts: rounding can
        // push a late-evening reset forward to the first bar (index 0, skipped).
        while (t.getTime() >= starts[0] - 86400000) {
            const boundary = new Date(t);
            boundary.setHours(0, 0, 0, 0);
            if (t.getTime() - boundary.getTime() > 43200000)
                boundary.setDate(boundary.getDate() + 1);
            const from = boundary.getTime();
            let i = 0;
            while (i < starts.length && !(starts[i] >= from))
                i++;
            if (i > 0 && i < starts.length && out.indexOf(i) < 0)
                out.push(i);
            t.setDate(t.getDate() - 7);
        }
    }
    return out.sort((a, b) => a - b);
}

// Stacked 30-day usage series for AiPopup: segments are ordered top-to-bottom
// so slot 0 (#1 model) sits on the bottom baseline in a QML Column, and
// overflow models beyond maxModels share slot -1 on top.
function dailyStacks(daily30, byModel30, priced, maxModels) {
    const limit = maxModels || 6;
    const top = (byModel30 || []).slice(0, limit).map(m => m.model);
    const slotOf = {};
    for (let i = 0; i < top.length; i++)
        slotOf[top[i]] = i;
    const days = [];
    for (const d of daily30 || []) {
        const total = Math.max(0, finite(priced ? d.cost : d.tokens && d.tokens.total) || 0);
        const bySlot = {};
        let other = 0;
        if (d.byModel && typeof d.byModel === "object") {
            for (const model of Object.keys(d.byModel)) {
                const rec = d.byModel[model];
                const v = rec ? finite(priced ? rec.cost : rec.tokens) : NaN;
                if (!(v > 0))
                    continue;
                if (model in slotOf)
                    bySlot[slotOf[model]] = (bySlot[slotOf[model]] || 0) + v;
                else
                    other += v;
            }
        } else if (total > 0) {
            bySlot[0] = total;
        }
        const raw = [];
        if (other > 0)
            raw.push({
                slot: -1,
                value: other
            });
        for (let i = top.length - 1; i >= 0; i--)
            if (bySlot[i] > 0)
                raw.push({
                    slot: i,
                    value: bySlot[i]
                });
        const segSum = raw.reduce((s, x) => s + x.value, 0);
        const segments = raw.map(x => ({
            slot: x.slot,
            value: x.value,
            share: segSum > 0 ? x.value / segSum : 0
        }));
        days.push({
            date: d.date || "",
            total: total,
            segments: segments
        });
    }
    const peak = Math.max(0.01, ...days.map(d => d.total));
    return {
        peak: peak,
        days: days
    };
}
