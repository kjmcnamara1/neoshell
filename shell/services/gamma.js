.pragma library

// wlsunset argv for the gamma service. Flags checked against wlsunset's main.c
// (getopt "hvo:t:T:l:L:S:s:d:g:E:e:"): it refuses -T <= -t, and refuses -l/-L
// together with -S/-s.

var MODES = ["auto", "manual", "off"];
var TEMP_MIN = 1000;
var TEMP_MAX = 6500;
var FALLBACK_SUNRISE = "07:00";
var FALLBACK_SUNSET = "19:00";

function validMode(m) {
    return MODES.indexOf(m) >= 0;
}

function clampTemp(k) {
    var n = Math.round(Number(k));
    if (!isFinite(n))
        return TEMP_MAX;
    return Math.max(TEMP_MIN, Math.min(TEMP_MAX, n));
}

// "HH:MM", 00:00–23:59.
function validTime(s) {
    var m = /^(\d{1,2}):(\d{2})$/.exec(String(s || ""));
    return m !== null && Number(m[1]) < 24 && Number(m[2]) < 60;
}

// o: {mode, temp, dayTemp, nightTemp, sunrise, sunset, transition,
//     located, lat, lon}. sunrise/sunset "" = follow the location.
// Returns the argv after "wlsunset", or [] for off.
function args(o) {
    if (o.mode === "manual") {
        // A fixed temperature: wlsunset needs high > low, so day is 1 K warmer.
        var k = clampTemp(o.temp);
        return ["-t", String(k), "-T", String(k + 1), "-S", FALLBACK_SUNRISE, "-s", FALLBACK_SUNSET];
    }
    if (o.mode !== "auto")
        return [];
    var night = clampTemp(o.nightTemp);
    var day = Math.max(clampTemp(o.dayTemp), night + 1);
    var out = ["-t", String(night), "-T", String(day)];
    var fixed = validTime(o.sunrise) && validTime(o.sunset);
    if (!fixed && o.located)
        return out.concat(["-l", String(o.lat), "-L", String(o.lon)]);
    out = out.concat(["-S", fixed ? o.sunrise : FALLBACK_SUNRISE, "-s", fixed ? o.sunset : FALLBACK_SUNSET]);
    if (o.transition > 0)
        out = out.concat(["-d", String(Math.round(o.transition))]);
    return out;
}

// Toggle: on -> off; off -> the configured default (auto if that is off too).
function toggled(mode, fallback) {
    if (mode !== "off")
        return "off";
    return validMode(fallback) && fallback !== "off" ? fallback : "auto";
}
