.pragma library

// The one candidate stream (by serial) whose sound followed a player's
// transition at `at` ms: on play, the stream whose audible run began after it;
// on pause, a stream heard before it (`before`) that is quiet now (not in
// `loud`). null when none or several did, so a guess is never stored.
function flipped(playing, at, before, loud, since) {
    const f = playing ? loud.filter(s => since[s] >= at - 400) : before.filter(s => loud.indexOf(s) < 0);
    return f.length === 1 ? f[0] : null;
}

// Stream ids with a pinned target in `pw-metadata` output (the rest follow the default sink).
function pinned(text) {
    const ids = [], re = /id:(\d+) key:'target\.(?:object|node)'/g;
    for (let m = re.exec(text); m; m = re.exec(text))
        if (ids.indexOf(Number(m[1])) < 0)
            ids.push(Number(m[1]));
    return ids;
}

const REMOTE_MPRIS = /^(?:org\.mpris\.MediaPlayer2\.)?(?:kdeconnect|gsconnect|valent)(?:\.|$)/i;
const REMOTE_DESKTOP = /(?:^|\.)(?:kdeconnect|gsconnect|valent)(?:\.|$)/i;

// True for MPRIS bridges representing another device (KDE Connect, GSConnect, Valent).
function isRemote(p) {
    if (!p)
        return false;
    return REMOTE_MPRIS.test(String(p.dbusName || "")) || REMOTE_DESKTOP.test(String(p.desktopEntry || ""));
}
