.pragma library

// Pure idle stage scheduler (spec §8.10; tested in tests/qml/tst_idle.qml).
//
// Config `[idle]`: dim, lock, dpms, suspend in seconds. lock/dpms/suspend count
// from the previous enabled stage; dim is how long *before* the first later
// stage the screens start dimming. 0 turns a stage off.
//
// schedule(cfg) -> [{name, at}] cumulative idle seconds, ascending, e.g.
//   {dim: 30, lock: 300, dpms: 300, suspend: 1200}
//   -> [{dim, 270}, {lock, 300}, {dpms, 600}, {suspend, 1800}]
// One IdleMonitor per entry (timeout = at). The active stage is the last one
// whose monitor is idle; moving between stages yields the actions to run.

const ORDER = ["lock", "dpms", "suspend"];

function num(v) {
    const n = Number(v);
    return isFinite(n) && n > 0 ? Math.round(n) : 0;
}

function schedule(cfg) {
    const c = cfg || {};
    const out = [];
    let t = 0;
    for (const name of ORDER) {
        const d = num(c[name]);
        if (d === 0)
            continue;
        t += d;
        out.push({
            name: name,
            at: t
        });
    }
    const dim = num(c.dim);
    if (dim > 0 && out.length > 0) {
        const at = Math.max(1, out[0].at - dim);
        if (at < out[0].at)
            out.unshift({
                name: "dim",
                at: at
            });
    }
    return out;
}

// Index of the active stage: the last entry whose monitor reports idle, -1 when
// active. `idle` is an array of booleans parallel to the schedule.
function current(sched, idle) {
    let i = -1;
    for (let k = 0; k < sched.length; k++)
        if (idle[k])
            i = k;
    return i;
}

// Actions for moving from stage index `from` to `to` (-1 = active):
//   forward: "dim", "lock", "dpms", "suspend" for every stage passed, in order
//            ("undim" once the screens are off or the session is locked)
//   back to active: "undim" if dimmed and not locked yet; "wake" if the dpms
//            stage was reached (umbriel, unlike niri, keeps outputs off on
//            input). A lock stays locked.
function actions(sched, from, to) {
    const out = [];
    if (to > from) {
        for (let k = from + 1; k <= to; k++)
            out.push(sched[k].name);
        if ((dimmedAt(sched, from) || out.indexOf("dim") >= 0) && !dimmedAt(sched, to))
            out.push("undim");
    } else if (to < from && to === -1) {
        if (dimmedAt(sched, from))
            out.push("undim");
        if (dpmsReached(sched, from))
            out.push("wake");
    }
    return out;
}

// Whether stage `k` is at or past the dpms stage (screens powered off).
function dpmsReached(sched, k) {
    for (let i = 0; i <= k && i < sched.length; i++)
        if (sched[i].name === "dpms")
            return true;
    return false;
}

// Whether the screens are dimmed while stage `k` is active: from the dim stage
// until the next stage (lock or dpms) takes over.
function dimmedAt(sched, k) {
    return k >= 0 && k < sched.length && sched[k].name === "dim";
}

// Why idle is inhibited, "" if it is not.
//   s = {manual: bool, inhibitMedia: bool, playing: bool,
//        apps: [regex strings], windows: [{app_id, title}]}
function inhibitReason(s) {
    if (s.manual)
        return "manual";
    if (s.inhibitMedia && s.playing)
        return "media";
    for (const pat of s.apps || []) {
        let re;
        try {
            re = new RegExp(pat);
        } catch (e) {
            continue;
        }
        const w = (s.windows || []).find(w => re.test(w.app_id || "") || re.test(w.title || ""));
        if (w)
            return "app " + (w.app_id || w.title);
    }
    return "";
}

// One-line `nsh idle status`.
function status(sched, stageIndex, reason, enabled) {
    if (!enabled)
        return "disabled ([modules.idle] enabled = false)";
    const plan = sched.map(s => s.name + "@" + s.at + "s").join(" ");
    const stage = stageIndex < 0 ? "active" : sched[stageIndex].name;
    return (reason ? "inhibited (" + reason + ")" : "stage " + stage) + "; " + (plan || "no stages");
}
