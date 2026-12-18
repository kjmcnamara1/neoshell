.pragma library

// Parsing for /sys/class/backlight reads (tests/qml/tst_levels.qml).
// "<device> <brightness> <max_brightness>" triplets -> the first with max > 0.
function parse(text) {
    const t = text.trim().split(/\s+/).filter(s => s !== "");
    for (let i = 0; i + 2 < t.length; i += 3) {
        const value = parseInt(t[i + 1]);
        const max = parseInt(t[i + 2]);
        if (max > 0 && !Number.isNaN(value))
            return {
                name: t[i],
                value,
                max
            };
    }
    return null;
}
