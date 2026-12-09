.pragma library

// Parsing for ddcutil output (tests/qml/tst_ddcutil.qml).

// `ddcutil detect --brief` -> { "<niri output>": <i2c bus number> }.
// Blocks are separated by blank lines; "Invalid display" blocks are skipped.
// The niri output name is the DRM connector without its "cardN-" prefix.
function parseDetect(text) {
    const displays = {};
    for (const block of text.split(/\n\s*\n/)) {
        if (/^\s*Invalid display/.test(block))
            continue;
        const bus = block.match(/I2C bus:\s*\/dev\/i2c-(\d+)/);
        const conn = block.match(/DRM connector:\s*card\d+-(\S+)/);
        if (bus && conn)
            displays[conn[1]] = parseInt(bus[1]);
    }
    return displays;
}

// `ddcutil getvcp 10 --brief` ("VCP 10 C <cur> <max>") -> { value, max } or null.
function parseGetvcp(text) {
    const m = text.match(/^VCP\s+10\s+C\s+(\d+)\s+(\d+)/m);
    if (!m || parseInt(m[2]) <= 0)
        return null;
    return {
        value: parseInt(m[1]),
        max: parseInt(m[2])
    };
}

// The raw VCP value `delta` percent from `value` (of `max`), clamped to 0..max.
function step(value, max, delta) {
    return Math.max(0, Math.min(max, Math.round(value + delta * max / 100)));
}
