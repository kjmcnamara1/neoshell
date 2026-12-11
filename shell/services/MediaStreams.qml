pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "mediastreams.js" as M

// Which PipeWire playback stream belongs to which MPRIS player, which streams
// are audible, and which follow the default sink. Browsers give every tab's
// stream the same name and process, so a player with several candidate streams
// is paired by watching which one falls silent when the player pauses (or
// starts when it plays). Peaks are polled, not followed per frame.
Singleton {
    id: root

    readonly property var players: Mpris.players.values // qmllint disable missing-property
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio) // qmllint disable missing-property
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio) // qmllint disable missing-property
    readonly property var links: Pipewire.linkGroups.values // qmllint disable missing-property
    readonly property int quietMs: 10000 // unpaired streams silent this long are hidden
    property var audible: [] // serials heard within quietMs; reassigned only when the set changes
    // stream serial → ownerKey of the player, learned on pause/play. Keyed with the
    // title too: a browser's one MPRIS player hops between its tabs' media sessions.
    property var owners: ({})
    property var pinned: [] // stream ids with a target.object (not following the default sink)
    // ownerKey → "default" or a sink name. `chosen`: picked in the popup, applied
    // to each new stream of that player (browsers close a paused tab's stream
    // and open a new one on play, which WirePlumber routes like the app's last
    // stream). `lastOut`: where its stream went, shown while it has none.
    property var chosen: ({})
    property var lastOut: ({})
    property var applied: ({}) // stream serial → chosen output already applied
    property var heard: ({}) // serial → ms of the last audible poll
    property var since: ({}) // serial → ms the current audible run started
    property var states: ({}) // ownerKey → last seen isPlaying (a new title is no transition)
    property var pending: [] // [{player, playing, at, before: [serial]}]

    function ownerKey(p: var): string {
        return p.dbusName + "\n" + p.trackTitle;
    }

    function serial(n: var): string {
        return String(n.properties["object.serial"] ?? n.id);
    }

    function isRemote(p: var): bool {
        return M.isRemote(p);
    }

    // Streams whose application matches the player's name/binary.
    function candidates(p: var): var {
        if (M.isRemote(p))
            return [];
        const keys = [p.identity, p.desktopEntry, p.dbusName.replace("org.mpris.MediaPlayer2.", "").split(".")[0]].filter(s => s).map(s => String(s).toLowerCase());
        return streams.filter(n => {
            const names = [n.properties["application.name"], n.properties["application.process.binary"], n.properties["application.id"]].filter(s => s).map(s => String(s).toLowerCase());
            return names.some(a => keys.some(k => a.includes(k) || k.includes(a)));
        });
    }

    // The player's stream: the learned one, the only candidate, or the only
    // audible candidate while playing. null when that's ambiguous.
    function streamOf(p: var): var {
        if (!p)
            return null;
        const c = candidates(p);
        const learned = c.find(n => owners[serial(n)] === ownerKey(p));
        if (learned)
            return learned;
        if (c.length === 1)
            return c[0];
        const loud = c.filter(n => audible.indexOf(serial(n)) >= 0 && owners[serial(n)] === undefined);
        return p.isPlaying && loud.length === 1 ? loud[0] : null;
    }

    // Unpaired streams worth a card: heard lately, or muted (muted audio reads silent).
    function shown(n: var): bool {
        return audible.indexOf(serial(n)) >= 0 || (n.audio !== null && n.audio.muted);
    }

    // The sink a stream's output is linked to: pulse moves don't set
    // target.object, and PwNodeLinkTracker stays empty here (quickshell 0.3.2).
    function sinkOf(st: var): var {
        const g = st ? links.find(l => l.source === st && sinks.indexOf(l.target) >= 0) : null;
        return g ? g.target : null;
    }

    // "default" or a sink name; "" when unknown.
    function outputOf(p: var, st: var): string {
        if (st) {
            const sink = sinkOf(st);
            return followsDefault(st) ? "default" : sink ? sink.name : "";
        }
        return p ? (chosen[ownerKey(p)] || lastOut[ownerKey(p)] || "default") : "";
    }

    // Move a stream to a sink name (pipewire-pulse does the move). "default"
    // drops its pinned target, so WirePlumber relinks it to the default sink.
    function moveTo(st: var, out: string): void {
        if (out === "default")
            Quickshell.execDetached(["sh", "-c", 'pw-metadata -d "$1" target.object; pw-metadata -d "$1" target.node', "sh", String(st.id)]);
        else
            Quickshell.execDetached(["sh", "-c", 'idx=$(pactl -f json list sink-inputs | jq -r --arg id "$1" \'.[] | select(.properties["object.id"] == $id) | .index\' | head -1); [ -n "$idx" ] && pactl move-sink-input "$idx" "$2"', "sh", String(st.id), out]);
        pinsSoon.restart();
    }

    // The popup's pick for a card: a player remembers it, so its next stream gets it too.
    function choose(p: var, st: var, out: string): void {
        if (p) {
            const c = Object.assign({}, chosen);
            c[ownerKey(p)] = out;
            chosen = c;
        }
        if (st) {
            applied[serial(st)] = true;
            moveTo(st, out);
        }
    }

    function followsDefault(n: var): bool {
        return n !== null && pinned.indexOf(n.id) < 0;
    }

    function refreshPins(): void {
        pins.running = false;
        pins.running = true;
    }

    function poll(): void {
        const now = Date.now();
        for (let i = 0; i < monitors.count; i++) {
            const m = monitors.objectAt(i);
            if (!m || !m.node || m.peak <= 0.001)
                continue;
            const s = serial(m.node);
            if (!(heard[s] >= now - 600))
                since[s] = now;
            heard[s] = now;
        }
        const all = streams.map(n => serial(n));
        for (const s in heard)
            if (all.indexOf(s) < 0) {
                delete heard[s];
                delete since[s];
                delete applied[s];
            }
        const live = all.filter(s => heard[s] >= now - quietMs);
        if (live.join() !== audible.join())
            audible = live;

        const seen = {};
        for (const p of players) {
            const was = states[ownerKey(p)];
            seen[ownerKey(p)] = p.isPlaying;
            if (was === undefined || was === p.isPlaying || candidates(p).length < 2)
                continue;
            pending.push({
                player: p,
                key: ownerKey(p),
                playing: p.isPlaying,
                at: now,
                before: candidates(p).map(n => serial(n)).filter(s => heard[s] >= now - 1500)
            });
        }
        states = seen;
        // Resolve 1.2 s later: pause → the one that went quiet; play → the one that started.
        const ripe = pending.filter(t => now - t.at >= 1200);
        pending = pending.filter(t => now - t.at < 1200);
        for (const t of ripe) {
            if (players.indexOf(t.player) < 0 || ownerKey(t.player) !== t.key)
                continue;
            const loud = candidates(t.player).map(n => serial(n)).filter(s => heard[s] >= now - 500);
            const won = M.flipped(t.playing, t.at, t.before, loud, since);
            if (won === null)
                continue;
            const o = {};
            for (const s in owners)
                if (owners[s] !== t.key && streams.some(n => serial(n) === s))
                    o[s] = owners[s];
            o[won] = t.key;
            owners = o;
        }

        const last = Object.assign({}, lastOut);
        for (const p of players) {
            const st = streamOf(p), key = ownerKey(p);
            if (!st)
                continue;
            if (chosen[key] && !applied[serial(st)]) {
                applied[serial(st)] = true;
                moveTo(st, chosen[key]);
            }
            last[key] = chosen[key] || outputOf(p, st) || last[key];
        }
        if (JSON.stringify(last) !== JSON.stringify(lastOut))
            lastOut = last;
    }

    PwObjectTracker {
        objects: root.streams
    }

    Instantiator {
        id: monitors

        // shortcut: mono streams aren't metered (quickshell 0.3.2 logs "missing channels" every buffer for
        // them), so they count as silent and stay hidden unless paired or muted; meter them once that's fixed.
        model: root.streams.filter(n => n.audio && n.audio.channels.length > 1)

        PwNodePeakMonitor {
            required property var modelData

            node: modelData
        }
    }

    Timer {
        running: root.streams.length > 0
        repeat: true
        interval: 250
        onTriggered: root.poll()
    }

    Timer {
        id: pinsSoon

        interval: 400
        onTriggered: root.refreshPins()
    }

    Process {
        id: pins

        command: ["pw-metadata"]
        stdout: StdioCollector {
            onStreamFinished: root.pinned = M.pinned(text)
        }
    }
}
