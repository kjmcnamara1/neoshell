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

// The n-th (1-based) weekday dow of month m; n = -1 is the last one.
function nthWeekday(y, m, dow, n) {
    if (n < 0) {
        const last = { y: y, m: m, d: daysInMonth(y, m) };
        return addDays(last, -((weekday(last) - dow + 7) % 7));
    }
    const first = { y: y, m: m, d: 1 };
    return addDays(first, (dow - weekday(first) + 7) % 7 + 7 * (n - 1));
}

// US federal holidays of year y as [{ y, m, d, name }]. Fixed-date ones that
// fall on a weekend also get an "(observed)" entry on the Friday/Monday (New
// Year's on a Saturday is observed on Dec 31 of the year before, so that entry
// lands in y - 1).
function usHolidays(y) {
    const out = [];
    function add(day, name) {
        out.push({ y: day.y, m: day.m, d: day.d, name: name });
    }
    function fixed(m, d, name) {
        const day = { y: y, m: m, d: d };
        add(day, name);
        const wd = weekday(day);
        if (wd === 6)
            add(addDays(day, -1), name + " (observed)");
        else if (wd === 0)
            add(addDays(day, 1), name + " (observed)");
    }
    fixed(0, 1, "New Year's Day");
    add(nthWeekday(y, 0, 1, 3), "Martin Luther King Jr. Day");
    add(nthWeekday(y, 1, 1, 3), "Washington's Birthday");
    add(nthWeekday(y, 4, 1, -1), "Memorial Day");
    if (y >= 2021)
        fixed(5, 19, "Juneteenth");
    fixed(6, 4, "Independence Day");
    add(nthWeekday(y, 8, 1, 1), "Labor Day");
    add(nthWeekday(y, 9, 1, 2), "Columbus Day");
    fixed(10, 11, "Veterans Day");
    add(nthWeekday(y, 10, 4, 4), "Thanksgiving Day");
    fixed(11, 25, "Christmas Day");
    return out;
}

// Gregorian Easter Sunday (anonymous / Meeus-Jones-Butcher algorithm).
function easter(y) {
    const a = y % 19, b = Math.floor(y / 100), c = y % 100;
    const d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25);
    const g = Math.floor((b - f + 1) / 3), h = (19 * a + b - d - g + 15) % 30;
    const i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
    const n = Math.floor((a + 11 * h + 22 * l) / 451), x = h + l - 7 * n + 114;
    return { y: y, m: Math.floor(x / 31) - 1, d: x % 31 + 1 };
}

function between(day, a, b) {
    return utc(day) >= utc(a) && utc(day) <= utc(b);
}

// Fixed-date solemnities (S), feasts of the Lord (L: kept on a Sunday) and
// feasts (F) of the General Roman Calendar, plus US-proper Guadalupe.
const FIXED_FEASTS = [
    [0, 1, "S", "Mary, Mother of God"],
    [0, 25, "F", "Conversion of St. Paul"],
    [1, 2, "L", "Presentation of the Lord"],
    [1, 22, "F", "Chair of St. Peter"],
    [2, 19, "S", "St. Joseph"],
    [2, 25, "S", "Annunciation of the Lord"],
    [3, 25, "F", "St. Mark"],
    [4, 3, "F", "Sts. Philip and James"],
    [4, 14, "F", "St. Matthias"],
    [4, 31, "F", "Visitation of Mary"],
    [5, 24, "S", "Nativity of St. John the Baptist"],
    [5, 29, "S", "Sts. Peter and Paul"],
    [6, 3, "F", "St. Thomas"],
    [6, 22, "F", "St. Mary Magdalene"],
    [6, 25, "F", "St. James"],
    [7, 6, "L", "Transfiguration of the Lord"],
    [7, 10, "F", "St. Lawrence"],
    [7, 15, "S", "Assumption of Mary"],
    [7, 24, "F", "St. Bartholomew"],
    [8, 8, "F", "Nativity of Mary"],
    [8, 14, "L", "Exaltation of the Holy Cross"],
    [8, 21, "F", "St. Matthew"],
    [8, 29, "F", "Sts. Michael, Gabriel and Raphael"],
    [9, 18, "F", "St. Luke"],
    [9, 28, "F", "Sts. Simon and Jude"],
    [10, 1, "S", "All Saints"],
    [10, 2, "L", "All Souls"],
    [10, 9, "L", "Dedication of the Lateran Basilica"],
    [10, 30, "F", "St. Andrew"],
    [11, 8, "S", "Immaculate Conception"],
    [11, 12, "F", "Our Lady of Guadalupe"],
    [11, 25, "S", "Christmas"],
    [11, 26, "F", "St. Stephen"],
    [11, 27, "F", "St. John"],
    [11, 28, "F", "Holy Innocents"]
];

// Catholic solemnities, feasts and the Easter cycle of year y as
// [{ y, m, d, name }], with USCCB dates (Epiphany, Ascension and Corpus
// Christi on Sunday). Movable days win: a solemnity they impede (or one on a
// Sunday of Advent, Lent or Easter) moves to the next day, St. Joseph in Holy
// Week to the Saturday before Palm Sunday, the Annunciation in Holy Week or
// the Easter octave to the Monday after it; impeded feasts and feasts on a
// Sunday are dropped (feasts of the Lord replace the Sunday).
function catholicFeasts(y) {
    const E = easter(y);
    const e = n => addDays(E, n);
    const xmas = { y: y, m: 11, d: 25 };
    const advent1 = addDays(xmas, -(weekday(xmas) || 7) - 21);
    const jan2 = { y: y, m: 0, d: 2 };
    const epiphany = addDays(jan2, (7 - weekday(jan2)) % 7);
    const dec26 = { y: y, m: 11, d: 26 };
    let holyFamily = addDays(dec26, (7 - weekday(dec26)) % 7);
    if (holyFamily.y !== y)
        holyFamily = { y: y, m: 11, d: 30 };
    const out = [
        [epiphany, "Epiphany of the Lord"],
        [addDays(epiphany, epiphany.d >= 7 ? 1 : 7), "Baptism of the Lord"],
        [e(-46), "Ash Wednesday"],
        [e(-7), "Palm Sunday"],
        [e(-3), "Holy Thursday"],
        [e(-2), "Good Friday"],
        [e(-1), "Holy Saturday"],
        [E, "Easter Sunday"],
        [e(7), "Divine Mercy Sunday"],
        [e(42), "Ascension of the Lord"],
        [e(49), "Pentecost"],
        [e(56), "Most Holy Trinity"],
        [e(63), "Corpus Christi"],
        [e(68), "Sacred Heart of Jesus"],
        [addDays(advent1, -7), "Christ the King"],
        [holyFamily, "Holy Family"]
    ].map(([day, name]) => ({ y: day.y, m: day.m, d: day.d, name: name }));
    const taken = day => out.some(o => same(o, day));
    const penitentialOrEaster = day => between(day, advent1, { y: y, m: 11, d: 24 }) || between(day, e(-46), e(49));
    for (const [m, d, rank, name] of FIXED_FEASTS) {
        let day = { y: y, m: m, d: d };
        if (name === "St. Joseph" && between(day, e(-7), e(-1)))
            day = e(-8);
        else if (name === "Annunciation of the Lord" && between(day, e(-7), e(7)))
            day = e(8);
        else if (rank === "S" && (taken(day) || weekday(day) === 0 && penitentialOrEaster(day)))
            day = addDays(day, name.startsWith("Nativity of St. John") ? -1 : 1);
        else if (rank !== "S" && (taken(day) || between(day, E, e(7)) || rank === "F" && weekday(day) === 0))
            continue;
        out.push({ y: day.y, m: day.m, d: day.d, name: name });
    }
    return out;
}

const cache = { us: {}, catholic: {} };

function yearList(kind, y) {
    const c = cache[kind];
    return c[y] ?? (c[y] = kind === "us" ? usHolidays(y) : catholicFeasts(y));
}

// What falls on a day: [{ name, kind: "us" | "catholic" }], US holidays first.
// US looks at y + 1 too, for the observed New Year's on Dec 31.
function events(day, us, catholic) {
    const out = [];
    if (!day)
        return out;
    if (us)
        for (const y of [day.y, day.y + 1])
            for (const h of yearList("us", y))
                if (same(h, day))
                    out.push({ name: h.name, kind: "us" });
    if (catholic)
        for (const f of yearList("catholic", day.y))
            if (same(f, day))
                out.push({ name: f.name, kind: "catholic" });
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
