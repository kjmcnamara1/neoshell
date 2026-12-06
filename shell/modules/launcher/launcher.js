.pragma library

// Launcher logic with no QML dependencies (tested in tests/qml/tst_launcher.qml):
// fuzzy ranking, frecency, routing a query to a provider by prefix, math
// detection, and the result store that drops stale async results.

// --- fuzzy ----------------------------------------------------------------

// Score `text` against `query` (both case-insensitive): -1 when the query is not
// a subsequence of the text. Higher is better: contiguous runs, word starts and
// a match at the very start earn bonuses; gaps and long texts cost a little.
function fuzzy(query, text) {
    const q = String(query).toLowerCase();
    const t = String(text).toLowerCase();
    if (q.length === 0)
        return 0;
    const sub = t.indexOf(q);
    if (sub >= 0) {
        const wordStart = sub === 0 || /[\s\-_./]/.test(t[sub - 1]);
        return 100 + (sub === 0 ? 50 : 0) + (wordStart ? 25 : 0) + q.length * 4 - t.length * 0.1;
    }
    let score = 0;
    let ti = 0;
    let prev = -2;
    for (let qi = 0; qi < q.length; qi++) {
        const c = q[qi];
        if (c === " ")
            continue;
        const found = t.indexOf(c, ti);
        if (found < 0)
            return -1;
        if (found === prev + 1)
            score += 6;
        else if (found === 0 || /[\s\-_./]/.test(t[found - 1]))
            score += 4;
        else
            score -= Math.min(3, found - ti) * 0.5;
        score += 1;
        prev = found;
        ti = found + 1;
    }
    return score - t.length * 0.1;
}

// Best fuzzy score over several fields; fields after the first count less.
function fuzzyFields(query, fields) {
    let best = -1;
    for (let i = 0; i < fields.length; i++) {
        if (!fields[i])
            continue;
        const s = fuzzy(query, fields[i]);
        if (s >= 0)
            best = Math.max(best, i === 0 ? s : s * 0.8);
    }
    return best;
}

// --- pins ------------------------------------------------------------------

// Pinned ids first, in pin order, each marked `pinned`; the rest keep their order.
function pinFirst(items, pins) {
    if (!pins || pins.length === 0)
        return items;
    const at = new Map(pins.map((id, i) => [id, i]));
    const top = items.filter(it => at.has(it.id)).sort((a, b) => at.get(a.id) - at.get(b.id)).map(it => Object.assign({}, it, {
        pinned: true
    }));
    return top.concat(items.filter(it => !at.has(it.id)));
}

function togglePin(pins, id) {
    return pins.indexOf(id) >= 0 ? pins.filter(p => p !== id) : pins.concat([id]);
}

// --- frecency -------------------------------------------------------------

const HALF_LIFE_MS = 14 * 24 * 3600 * 1000;
const FRECENCY_MAX = 300;

// entry: {count, last} (last = epoch ms). Launch count decayed by age.
function frecency(entry, now) {
    if (!entry || !entry.count)
        return 0;
    const age = Math.max(0, now - (entry.last || 0));
    return entry.count * Math.pow(0.5, age / HALF_LIFE_MS);
}

// A new map with `id` launched at `now`, pruned to the FRECENCY_MAX best.
function bump(map, id, now) {
    const out = Object.assign({}, map || {});
    const e = out[id] || {count: 0, last: 0};
    out[id] = {count: e.count + 1, last: now};
    const ids = Object.keys(out);
    if (ids.length > FRECENCY_MAX) {
        ids.sort((a, b) => frecency(out[b], now) - frecency(out[a], now));
        for (const drop of ids.slice(FRECENCY_MAX))
            delete out[drop];
    }
    return out;
}

// Rank items: fields(item) -> [primary, ...secondary] strings. Empty query keeps
// every item, ordered by frecency then title; otherwise non-matches are dropped
// and frecency nudges the fuzzy score (log-scaled so it never beats a far
// better match). freq: map id -> {count, last} or null.
function rank(items, query, fields, freq, now, limit) {
    const q = String(query).trim();
    const scored = [];
    for (const item of items) {
        const f = freq ? frecency(freq[item.id], now) : 0;
        let s;
        if (q.length === 0) {
            s = f;
        } else {
            s = fuzzyFields(q, fields(item));
            if (s < 0)
                continue;
            s += Math.log(1 + f) * 8;
        }
        scored.push({item: item, score: s});
    }
    scored.sort((a, b) => b.score - a.score || String(a.item.title).localeCompare(String(b.item.title)));
    const out = scored.map(x => x.item);
    return limit ? out.slice(0, limit) : out;
}

// --- routing --------------------------------------------------------------

// Plain arithmetic, e.g. "2+2", "(3 * 4) / 7", "2^10", "sqrt(2)*3", "10%".
function looksLikeMath(text) {
    const t = String(text).trim();
    if (!/\d/.test(t))
        return false;
    if (!/^[\d\s.,+\-*/^%()!]*(?:(?:sqrt|sin|cos|tan|log|ln|exp|abs|pi)[\d\s.,+\-*/^%()!]*)*$/i.test(t))
        return false;
    return /[+\-*/^%!]|\w\(/.test(t.replace(/^-/, ""));
}

// providers: [{name, prefix: [..]}] where the default provider has prefix [""].
// Returns {provider, query}. The longest matching prefix wins; with no prefix,
// math goes to `calc` and anything else to the default provider.
function route(text, providers) {
    let best = null;
    let bestLen = -1;
    let fallback = null;
    for (const p of providers) {
        for (const pre of p.prefix) {
            if (pre === "") {
                fallback = p;
            } else if (text.startsWith(pre) && pre.length > bestLen) {
                best = p;
                bestLen = pre.length;
            }
        }
    }
    if (best)
        return {provider: best, query: text.slice(bestLen).trim()};
    if (looksLikeMath(text)) {
        const calc = providers.find(p => p.name === "calc");
        if (calc)
            return {provider: calc, query: text.trim()};
    }
    return {provider: fallback, query: text.trim()};
}

function byName(providers, name) {
    return providers.find(p => p.name === name) || null;
}

// --- results --------------------------------------------------------------

// The result store: every query bumps `gen`; an async delivery for an older
// generation is dropped. `keep` holds the old items on screen until the new
// ones arrive (same provider); otherwise the list empties at once.
function results() {
    return {gen: 0, items: [], pending: false};
}

function begin(store, keep) {
    return {gen: store.gen + 1, items: keep ? store.items : [], pending: true};
}

function deliver(store, gen, items) {
    if (gen !== store.gen)
        return store;
    return {gen: store.gen, items: items || [], pending: false};
}

// Clamp a selection index into [0, count).
function clamp(index, count) {
    return count <= 0 ? 0 : Math.max(0, Math.min(index, count - 1));
}
