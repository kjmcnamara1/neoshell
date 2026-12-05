.pragma library

// "<when> <text>" -> {at: epoch ms, text} or {error}. When: a duration
// (90s, 10m, 1h30m, 2h) from now, or a clock time (14:30, 9:05, 7pm, 7:30am)
// today, tomorrow if already past. Pure; tested in tests/qml/tst_reminders.qml.
function parse(input, now) {
    const s = String(input || "").trim();
    const m = /^(\S+)\s+(.+)$/.exec(s);
    if (!m)
        return {error: "type a time then the reminder, e.g. 10m tea or 14:30 call"};
    const when = m[1].toLowerCase(), text = m[2].trim();
    const dur = /^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$/.exec(when);
    if (dur && (dur[1] || dur[2] || dur[3])) {
        const ms = ((+dur[1] || 0) * 3600 + (+dur[2] || 0) * 60 + (+dur[3] || 0)) * 1000;
        return ms > 0 ? {at: now + ms, text: text} : {error: "the delay must be more than 0"};
    }
    const clock = /^(\d{1,2})(?::(\d{2}))?(am|pm)?$/.exec(when);
    if (clock && (clock[2] !== undefined || clock[3])) {
        let h = +clock[1];
        const min = +(clock[2] || 0);
        if (clock[3]) {
            if (h < 1 || h > 12)
                return {error: "12-hour times run 1-12"};
            h = h % 12 + (clock[3] === "pm" ? 12 : 0);
        }
        if (h > 23 || min > 59)
            return {error: "no such time: " + m[1]};
        const d = new Date(now);
        d.setHours(h, min, 0, 0);
        if (d.getTime() <= now)
            d.setDate(d.getDate() + 1);
        return {at: d.getTime(), text: text};
    }
    return {error: "unknown time '" + m[1] + "' (10m, 1h30m, 14:30, 7pm)"};
}

// Split reminders into those due at `now` and the rest.
function due(list, now) {
    return {
        fire: (list || []).filter(r => r.at <= now),
        keep: (list || []).filter(r => r.at > now)
    };
}
