.pragma library

// Pure logic for the Location and Weather services (tests/qml/tst_weather.qml).
// Parsers never throw: they return { error: "<reason>" } on bad input.

function round2(x) {
    return Math.round(x * 100) / 100;
}

// A finite number from a JSON number or numeric string, else NaN.
function num(v) {
    if (typeof v === "number")
        return isFinite(v) ? v : NaN;
    if (typeof v === "string" && v.trim() !== "")
        return isFinite(+v) ? +v : NaN;
    return NaN;
}

function parseJson(text) {
    if (typeof text !== "string" || text.trim() === "")
        return {
            error: "no response"
        };
    try {
        const j = JSON.parse(text);
        if (j === null || typeof j !== "object" || Array.isArray(j))
            return {
                error: "response is not a JSON object"
            };
        return {
            json: j
        };
    } catch (e) {
        return {
            error: "invalid JSON: " + text.trim().slice(0, 80)
        };
    }
}

// IP geolocation response -> { lat, lon, city } (2-decimal lat/lon) or { error }.
// ipapi.co: { latitude, longitude, city } or { error: true, reason }.
// ip-api.com: { status: "success", lat, lon, city } or { status: "fail", message }.
function parseLocation(text) {
    const p = parseJson(text);
    if (p.error)
        return p;
    const j = p.json;
    if (j.error)
        return {
            error: String(j.reason || j.message || "provider error")
        };
    if (j.status === "fail")
        return {
            error: String(j.message || "provider error")
        };
    const lat = num(j.latitude !== undefined ? j.latitude : j.lat);
    const lon = num(j.longitude !== undefined ? j.longitude : j.lon);
    if (!(Math.abs(lat) <= 90 && Math.abs(lon) <= 180))
        return {
            error: "no coordinates in response"
        };
    return {
        lat: round2(lat),
        lon: round2(lon),
        city: typeof j.city === "string" ? j.city : ""
    };
}

function forecastUrl(lat, lon, units) {
    let url = "https://api.open-meteo.com/v1/forecast" + "?latitude=" + round2(lat) + "&longitude=" + round2(lon) + "&current=temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,wind_direction_10m,relative_humidity_2m,pressure_msl,cloud_cover,uv_index,visibility,precipitation" + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day" + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset" + "&forecast_days=14&timezone=auto";
    if (units === "imperial")
        url += "&temperature_unit=fahrenheit&wind_speed_unit=mph";
    return url;
}

// Open-Meteo forecast response -> { current, hourly, daily } or { error }.
// hourly: the 72 hours from the current hour on; daily: up to 14 days (times are local, timezone=auto).
// A missing precipitation probability reads as 0.
function parseForecast(text) {
    const p = parseJson(text);
    if (p.error)
        return p;
    const j = p.json;
    if (j.error)
        return {
            error: String(j.reason || "forecast error")
        };
    const c = j.current, h = j.hourly, d = j.daily;
    if (!c || !h || !d || !Array.isArray(h.time) || !Array.isArray(d.time) || typeof c.time !== "string" || isNaN(num(c.temperature_2m)) || isNaN(num(c.weather_code)))
        return {
            error: "unexpected forecast response"
        };
    const at = (arr, i) => (Array.isArray(arr) ? arr[i] : undefined);
    const prob = v => (isNaN(num(v)) ? 0 : num(v));

    const current = {
        temp: num(c.temperature_2m),
        apparent: num(c.apparent_temperature),
        code: num(c.weather_code),
        isDay: num(c.is_day) === 1,
        wind: num(c.wind_speed_10m),
        windDir: num(c.wind_direction_10m),
        humidity: num(c.relative_humidity_2m),
        pressure: num(c.pressure_msl),
        cloud: num(c.cloud_cover),
        uv: num(c.uv_index),
        visibility: num(c.visibility), // metres (feet with imperial units)
        precip: num(c.precipitation)
    };

    const hour = c.time.slice(0, 13) + ":00";
    let start = h.time.findIndex(t => typeof t === "string" && t >= hour);
    if (start < 0)
        start = h.time.length;
    const hourly = [];
    for (let i = start; i < h.time.length && hourly.length < 72; i++)
        hourly.push({
            time: h.time[i],
            temp: num(at(h.temperature_2m, i)),
            code: num(at(h.weather_code, i)),
            isDay: at(h.is_day, i) === undefined ? true : num(at(h.is_day, i)) === 1,
            precipProb: prob(at(h.precipitation_probability, i))
        });

    const daily = [];
    for (let i = 0; i < d.time.length && daily.length < 14; i++)
        daily.push({
            date: d.time[i],
            min: num(at(d.temperature_2m_min, i)),
            max: num(at(d.temperature_2m_max, i)),
            code: num(at(d.weather_code, i)),
            precipProb: prob(at(d.precipitation_probability_max, i)),
            sunrise: String(at(d.sunrise, i) || ""),
            sunset: String(at(d.sunset, i) || "")
        });

    return {
        current: current,
        hourly: hourly,
        daily: daily,
        utcOffset: isNaN(num(j.utc_offset_seconds)) ? null : num(j.utc_offset_seconds)
    };
}

// Delay before retry number `failures` (1, 2, ...): base doubling, capped.
function backoff(failures, baseMs, capMs) {
    return Math.min(capMs, baseMs * Math.pow(2, Math.max(0, failures - 1)));
}

const descriptions = {
    0: "Clear sky",
    1: "Mainly clear",
    2: "Partly cloudy",
    3: "Overcast",
    45: "Fog",
    48: "Rime fog",
    51: "Light drizzle",
    53: "Drizzle",
    55: "Dense drizzle",
    56: "Light freezing drizzle",
    57: "Freezing drizzle",
    61: "Light rain",
    63: "Rain",
    65: "Heavy rain",
    66: "Light freezing rain",
    67: "Freezing rain",
    71: "Light snow",
    73: "Snow",
    75: "Heavy snow",
    77: "Snow grains",
    80: "Light showers",
    81: "Showers",
    82: "Violent showers",
    85: "Light snow showers",
    86: "Snow showers",
    95: "Thunderstorm",
    96: "Thunderstorm, light hail",
    99: "Thunderstorm, heavy hail"
};

// WMO weather interpretation code (Open-Meteo weather_code) -> text.
function describe(code) {
    return descriptions[code] || "Unknown";
}

// WMO code -> Nerd Font (Weather Icons) glyph; [day, night] where they differ.
const icons = {
    0: ["", ""],
    1: ["", ""],
    2: ["", ""],
    3: [""],
    45: ["", ""],
    48: ["", ""],
    51: [""],
    53: [""],
    55: [""],
    56: [""],
    57: [""],
    61: [""],
    63: [""],
    65: [""],
    66: [""],
    67: [""],
    71: [""],
    73: [""],
    75: [""],
    77: [""],
    80: ["", ""],
    81: ["", ""],
    82: ["", ""],
    85: ["", ""],
    86: ["", ""],
    95: [""],
    96: [""],
    99: [""]
};

function icon(code, isDay) {
    const pair = icons[code];
    if (!pair)
        return "";
    return !isDay && pair.length > 1 ? pair[1] : pair[0];
}

// WMO code -> colour family for the coloured bar/popup glyph.
function tone(code, isDay) {
    if (code === 0 || code === 1)
        return isDay ? "sun" : "moon";
    if (code === 2 || code === 3)
        return "cloud";
    if (code === 45 || code === 48)
        return "fog";
    if ((code >= 71 && code <= 77) || code === 85 || code === 86)
        return "snow";
    if (code >= 95)
        return "storm";
    if (code >= 51)
        return "rain";
    return "cloud";
}

// WMO code -> { back, cloud, precip } element layers for multi-colour icons.
function parts(code, isDay) {
    const sky = isDay ? "sun" : "moon";
    if (code === 0)
        return { back: sky, cloud: "", precip: "" };
    if (code === 1 || code === 2)
        return { back: sky, cloud: "single", precip: "" };
    if (code === 3)
        return { back: "", cloud: "double", precip: "" };
    if (code === 45 || code === 48)
        return { back: sky, cloud: "", precip: "fog" };
    if (code === 51 || code === 53 || code === 55)
        return { back: "", cloud: "single", precip: "drizzle" };
    if (code === 56 || code === 57 || code === 66 || code === 67)
        return { back: "", cloud: "single", precip: "sleet" };
    if (code === 61 || code === 63 || code === 65)
        return { back: "", cloud: "single", precip: "rain" };
    if ((code >= 71 && code <= 77))
        return { back: "", cloud: "single", precip: "snow" };
    if (code === 80 || code === 81 || code === 82)
        return { back: sky, cloud: "single", precip: "rain" };
    if (code === 85 || code === 86)
        return { back: sky, cloud: "single", precip: "snow" };
    if (code === 95)
        return { back: "", cloud: "single", precip: "storm" };
    if (code === 96 || code === 99)
        return { back: "", cloud: "single", precip: "hail" };
    return { back: "", cloud: "single", precip: "" };
}

// Degrees -> 8-point compass name.
function compass(deg) {
    if (isNaN(deg))
        return "";
    return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Math.round(((deg % 360) + 360) % 360 / 45) % 8];
}

// Catmull-Rom points -> cubic Bézier segments for a smooth line through every
// point: [{c1x, c1y, c2x, c2y, x, y}] after starting at pts[0].
function smooth(pts) {
    const out = [];
    for (let i = 0; i + 1 < pts.length; i++) {
        const p0 = pts[Math.max(0, i - 1)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[Math.min(pts.length - 1, i + 2)];
        out.push({
            c1x: p1.x + (p2.x - p0.x) / 6,
            c1y: p1.y + (p2.y - p0.y) / 6,
            c2x: p2.x - (p3.x - p1.x) / 6,
            c2y: p2.y - (p3.y - p1.y) / 6,
            x: p2.x,
            y: p2.y
        });
    }
    return out;
}

// Place search (Open-Meteo geocoding; no key).
function geocodeUrl(query) {
    return "https://geocoding-api.open-meteo.com/v1/search?count=8&language=en&format=json&name=" + encodeURIComponent(String(query).trim());
}

// Geocoding response -> [{name, label, lat, lon, timezone}] or {error}.
function parseGeocode(text) {
    const p = parseJson(text);
    if (p.error)
        return p;
    const list = Array.isArray(p.json.results) ? p.json.results : [];
    return list.filter(g => !isNaN(num(g.latitude)) && !isNaN(num(g.longitude)) && typeof g.name === "string").map(g => ({
                name: g.name,
                label: [g.name, g.admin1, g.country].filter((v, i, a) => v && a.indexOf(v) === i).join(", "),
                lat: round2(num(g.latitude)),
                lon: round2(num(g.longitude)),
                timezone: typeof g.timezone === "string" ? g.timezone : ""
            }));
}

// `date` shown as wall-clock time at a place `offset` seconds from UTC (for
// Qt.formatDateTime, which formats in local time). null offset = unchanged.
function atOffset(date, offset) {
    if (offset === null || offset === undefined || isNaN(offset))
        return date;
    return new Date(date.getTime() + (offset + date.getTimezoneOffset() * 60) * 1000);
}

const moonNames = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"];

// Lunar phase for a "YYYY-MM-DD" date at UTC noon -> { phase, glyph, name } or null.
// `phase` is in [0, 1); `glyph` is a 28-step Weather Icons moon glyph (U+E38D..U+E3A8).
function moonPhase(dateStr) {
    if (typeof dateStr !== "string")
        return null;
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(dateStr);
    if (!m)
        return null;
    const ms = Date.UTC(+m[1], +m[2] - 1, +m[3], 12, 0, 0);
    const epochMs = 947182440000; // 2000-01-06 18:14 UTC (New Moon)
    const synodicMs = 29.530588853 * 86400000;
    const phase = ((((ms - epochMs) % synodicMs) + synodicMs) % synodicMs) / synodicMs;
    const step = Math.round(phase * 28) % 28;
    return {
        phase: phase,
        glyph: String.fromCodePoint(0xE38D + step),
        name: moonNames[Math.round(phase * 8) % 8]
    };
}
