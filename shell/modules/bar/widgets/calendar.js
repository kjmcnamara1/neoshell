.pragma library

// Calendar date math (pure; tests/qml/tst_calendar.qml). A day is
// { y, m, d } with m 0-based, like JS Date. Weekdays are 0 = Sunday … 6 =
// Saturday (QML Locale.firstDayOfWeek uses the same numbering; 7 is read as
// Sunday too). Arithmetic goes through UTC so DST never shifts a day.

function utc(day) {
    return Date.UTC(day.y, day.m, day.d);
}

function fromUtc(ms) {
    const t = new Date(ms);
    return {
        y: t.getUTCFullYear(),
        m: t.getUTCMonth(),
        d: t.getUTCDate()
    };
}

// Local calendar date of a JS Date.
function fromDate(date) {
    return {
        y: date.getFullYear(),
        m: date.getMonth(),
        d: date.getDate()
    };
}

function same(a, b) {
    return !!a && !!b && a.y === b.y && a.m === b.m && a.d === b.d;
}

function daysInMonth(y, m) {
    return new Date(Date.UTC(y, m + 1, 0)).getUTCDate();
}

function weekday(day) {
    return new Date(utc(day)).getUTCDay();
}

function addDays(day, n) {
    return fromUtc(utc(day) + n * 86400000);
}

// Same day n months later, clamped to that month's length (Jan 31 + 1 → Feb 28/29).
function addMonths(day, n) {
    const total = day.y * 12 + day.m + n;
    const y = Math.floor(total / 12), m = total - y * 12;
    return {
        y: y,
        m: m,
        d: Math.min(day.d, daysInMonth(y, m))
    };
}

// ISO 8601 week number (weeks start Monday; week 1 holds the year's first Thursday).
function isoWeek(day) {
    const thursday = addDays(day, 3 - (weekday(day) + 6) % 7);
    const jan1 = {
        y: thursday.y,
        m: 0,
        d: 1
    };
    return 1 + Math.floor((utc(thursday) - utc(jan1)) / (7 * 86400000));
}

// Six rows of seven days covering month m of year y, starting on firstDow.
// Each row: { week: ISO week of the row's Thursday, days: [{ y, m, d, inMonth }] }.
// (The Thursday sits in one ISO week whichever day the row starts on.)
function grid(y, m, firstDow) {
    const fd = ((firstDow | 0) % 7 + 7) % 7;
    const first = {
        y: y,
        m: m,
        d: 1
    };
    let cur = addDays(first, -((weekday(first) - fd + 7) % 7));
    const rows = [];
    for (let r = 0; r < 6; r++) {
        const days = [];
        let week = 0;
        for (let c = 0; c < 7; c++) {
            days.push({
                y: cur.y,
                m: cur.m,
                d: cur.d,
                inMonth: cur.y === y && cur.m === m
            });
            if (weekday(cur) === 4)
                week = isoWeek(cur);
            cur = addDays(cur, 1);
        }
        rows.push({
            week: week,
            days: days
        });
    }
    return rows;
}

// Weekday numbers in column order for a grid starting on firstDow.
function columns(firstDow) {
    const fd = ((firstDow | 0) % 7 + 7) % 7;
    const out = [];
    for (let i = 0; i < 7; i++)
        out.push((fd + i) % 7);
    return out;
}

// Selected day after a calendar action, or null when the action does not move
// the selection. h/l day, j/k week, H/L ([/]) month, J/K year, t today.
function step(day, action, today) {
    switch (action) {
    case "left":
        return addDays(day, -1);
    case "right":
        return addDays(day, 1);
    case "up":
        return addDays(day, -7);
    case "down":
        return addDays(day, 7);
    case "prev_page":
        return addMonths(day, -1);
    case "next_page":
        return addMonths(day, 1);
    case "next_year":
        return addMonths(day, 12);
    case "prev_year":
        return addMonths(day, -12);
    case "today":
        return {
            y: today.y,
            m: today.m,
            d: today.d
        };
    }
    return null;
}
