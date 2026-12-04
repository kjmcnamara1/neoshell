.pragma library

// Pure greeter helpers (tested in tests/qml/tst_greeter.qml): users from
// /etc/passwd, sessions from wayland-sessions/*.desktop, Exec splitting.

const NO_LOGIN = /(nologin|\/false|\/sync|\/shutdown|\/halt)$/;

// /etc/passwd text -> [{name, uid, display, home}] for uid in [minUid, 60000),
// login shells only, sorted by uid.
function parsePasswd(text, minUid) {
    const min = minUid === undefined || minUid === null || isNaN(Number(minUid)) ? 1000 : Number(minUid);
    const out = [];
    for (const line of String(text || "").split("\n")) {
        const f = line.split(":");
        if (f.length < 7 || line.startsWith("#"))
            continue;
        const uid = Number(f[2]);
        if (!(uid >= min && uid < 60000) || NO_LOGIN.test(f[6].trim()))
            continue;
        const gecos = f[4].split(",")[0].trim();
        out.push({
            name: f[0],
            uid: uid,
            display: gecos || f[0],
            home: f[5]
        });
    }
    return out.sort((a, b) => a.uid - b.uid);
}

// One .desktop file -> {name, exec, desktopNames} from its [Desktop Entry]
// group, or null when hidden/NoDisplay or missing Name/Exec. Localised keys
// (Name[de]) are ignored.
function parseDesktop(text, file) {
    let inEntry = false;
    const kv = {};
    for (const raw of String(text || "").split("\n")) {
        const line = raw.trim();
        if (line.startsWith("[")) {
            inEntry = line === "[Desktop Entry]";
            continue;
        }
        if (!inEntry || line === "" || line.startsWith("#"))
            continue;
        const i = line.indexOf("=");
        if (i < 0)
            continue;
        const key = line.slice(0, i).trim();
        if (!(key in kv))
            kv[key] = line.slice(i + 1).trim();
    }
    if (kv.Hidden === "true" || kv.NoDisplay === "true" || !kv.Name || !kv.Exec)
        return null;
    return {
        name: kv.Name,
        exec: kv.Exec,
        desktopNames: kv.DesktopNames || "",
        file: file || ""
    };
}

// Desktop-entry Exec -> argv: double quotes group (with \" \\ \$ \` escapes),
// field codes (%f %U …) are dropped, %% is a literal %.
function splitExec(exec) {
    const argv = [];
    let cur = "", has = false, quoted = false;
    const s = String(exec || "");
    for (let i = 0; i < s.length; i++) {
        const c = s[i];
        if (quoted) {
            if (c === "\\" && i + 1 < s.length && "\"`$\\".includes(s[i + 1])) {
                cur += s[++i];
            } else if (c === "\"") {
                quoted = false;
            } else {
                cur += c;
            }
            continue;
        }
        if (c === "\"") {
            quoted = true;
            has = true;
        } else if (c === " " || c === "\t") {
            if (has)
                argv.push(cur);
            cur = "";
            has = false;
        } else if (c === "%" && i + 1 < s.length) {
            const n = s[++i];
            if (n === "%") {
                cur += "%";
                has = true;
            }
        } else {
            cur += c;
            has = true;
        }
    }
    if (has)
        argv.push(cur);
    return argv;
}

// Environment for greetd's start_session.
function sessionEnv(session) {
    const env = ["XDG_SESSION_TYPE=wayland"];
    if (session && session.desktopNames)
        env.push("XDG_CURRENT_DESKTOP=" + session.desktopNames.replace(/;+$/, "").replace(/;/g, ":"));
    return env;
}

// Sessions sorted by name, unique by name (first directory wins).
function sortSessions(list) {
    const seen = {};
    return list.filter(s => s && !seen[s.name] && (seen[s.name] = true)).sort((a, b) => a.name.toLowerCase() < b.name.toLowerCase() ? -1 : a.name.toLowerCase() > b.name.toLowerCase() ? 1 : 0);
}

function cycle(n, index, delta) {
    return n <= 0 ? 0 : ((index + delta) % n + n) % n;
}

// Index of `key` in list by `field`, else 0.
function indexOf(list, field, key) {
    const i = list.findIndex(x => x[field] === key);
    return i < 0 ? 0 : i;
}
