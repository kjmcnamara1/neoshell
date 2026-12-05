.pragma library

// /proc parsers for the SysStats service (pure; tested in tests/qml/tst_sysstat.qml).

// Aggregate `cpu` line of /proc/stat -> {busy, total} jiffies, or null.
function parseStat(text) {
    const m = /^cpu\s+(.*)$/m.exec(text || "");
    if (!m)
        return null;
    const f = m[1].trim().split(/\s+/).map(Number);
    if (f.length < 4 || f.some(isNaN))
        return null;
    // user nice system idle iowait irq softirq steal (guest is already in user)
    const total = f.slice(0, 8).reduce((a, b) => a + b, 0);
    const idle = f[3] + (f[4] || 0);
    return {
        busy: total - idle,
        total: total
    };
}

// CPU usage 0–1 between two parseStat samples (0 when unknown).
function cpuUsage(prev, cur) {
    if (!prev || !cur || cur.total <= prev.total)
        return 0;
    return Math.max(0, Math.min(1, (cur.busy - prev.busy) / (cur.total - prev.total)));
}

// /proc/meminfo -> used fraction 0–1 (MemTotal − MemAvailable), or 0.
function memUsage(text) {
    const field = name => {
        const m = new RegExp("^" + name + ":\\s+(\\d+)", "m").exec(text || "");
        return m ? Number(m[1]) : NaN;
    };
    const total = field("MemTotal");
    const avail = field("MemAvailable");
    if (!(total > 0) || isNaN(avail))
        return 0;
    return Math.max(0, Math.min(1, (total - avail) / total));
}

// /proc/meminfo -> {total, used, swapTotal, swapUsed} in bytes (0s when unknown).
function memInfo(text) {
    const field = name => {
        const m = new RegExp("^" + name + ":\\s+(\\d+)", "m").exec(text || "");
        return m ? Number(m[1]) * 1024 : 0;
    };
    const total = field("MemTotal");
    const swapTotal = field("SwapTotal");
    return {
        total: total,
        used: total > 0 ? total - field("MemAvailable") : 0,
        swapTotal: swapTotal,
        swapUsed: swapTotal > 0 ? swapTotal - field("SwapFree") : 0
    };
}

// Bytes -> "11.2" GiB string with one decimal.
function gib(bytes) {
    return (bytes / 1073741824).toFixed(1);
}

// Usage 0-1 -> "ok" | "warn" | "urgent" at the given thresholds.
function level(v, warn, urgent) {
    return v >= urgent ? "urgent" : v >= warn ? "warn" : "ok";
}

// Append v to a ring of at most n samples (new array).
function push(list, v, n) {
    const out = (list || []).concat([v]);
    return out.length > n ? out.slice(out.length - n) : out;
}
