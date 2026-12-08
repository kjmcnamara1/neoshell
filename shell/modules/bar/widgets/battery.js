.pragma library

// Battery helpers (pure; tests/qml/tst_battery.qml).

// Nerd Font battery glyph: battery-10..100 (F007A..F0079), charging F089C..F0085.
function glyph(pct, charging) {
    const step = Math.max(0, Math.min(9, Math.floor(pct / 10)));
    if (charging)
        return String.fromCodePoint([0xF089C, 0xF0086, 0xF0087, 0xF0088, 0xF089D, 0xF0089, 0xF089E, 0xF008A, 0xF008B, 0xF0085][step]);
    return String.fromCodePoint(pct >= 98 ? 0xF0079 : [0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079][step]);
}

// Output of `gdbus call … Device.GetHistory charge …`:
// ([(uint32 1796669634, 68.0, uint32 0), (1796667698, 83.5, 2), …],)
// → [{t, pct, state}] oldest first. UPower pads gaps with (t, 0.0, 0): dropped.
function parseHistory(text) {
    const out = [];
    const re = /\(\s*(?:uint32\s+)?(\d+),\s*([\d.]+),\s*(?:uint32\s+)?(\d+)\s*\)/g;
    let m;
    while ((m = re.exec(text)) !== null) {
        const pct = parseFloat(m[2]);
        const state = parseInt(m[3]);
        if (pct > 0 || state !== 0)
            out.push({
                t: parseInt(m[1]),
                pct: pct,
                state: state
            });
    }
    return out.sort((a, b) => a.t - b.t);
}

// `hours` bins ending at `now` (seconds), oldest first. A bin is the mean of
// its samples (`state` is its last sample's: 1 = charging); a bin without
// samples is null (the chart leaves a gap).
function hourly(points, now, hours) {
    const bins = [];
    const sorted = points.slice().sort((a, b) => a.t - b.t);
    for (let k = 0; k < hours; k++) {
        const end = now - (hours - 1 - k) * 3600;
        const start = end - 3600;
        const inBin = sorted.filter(p => p.t > start && p.t <= end);
        bins.push(inBin.length === 0 ? null : {
            pct: inBin.reduce((s, p) => s + p.pct, 0) / inBin.length,
            state: inBin[inBin.length - 1].state,
            end: end
        });
    }
    return bins;
}

// "1 h 05 min" / "42 min" / "—".
function duration(seconds) {
    if (!(seconds > 0))
        return "—";
    const m = Math.round(seconds / 60);
    return (m >= 60 ? Math.floor(m / 60) + " h " + String(m % 60).padStart(2, "0") : m % 60) + " min";
}

// Signed watts: "+12.4 W" charging, "−8.1 W" draining, "—" when idle.
function rate(watts, charging) {
    const w = Math.abs(watts);
    return w > 0.05 ? (charging ? "+" : "−") + w.toFixed(1) + " W" : "—";
}
