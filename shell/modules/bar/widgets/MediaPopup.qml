pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.theme

// Every playback source as a card: MPRIS players first, then PipeWire
// playback streams no player owns (games, browsers without MPRIS, …). j/k
// selects one. Space play/pause, h/l seek ∓5 s, H/L ∓30 s, n/p next/previous
// track (players), +/- volume, Enter moves its audio to the next output
// device. Volume is the source's PipeWire stream when found, else MPRIS.
BarPopup {
    id: root

    readonly property var players: Mpris.players.values // qmllint disable missing-property
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio) // qmllint disable missing-property
    // [{player (or null), stream (or null)}]
    readonly property var entries: {
        const owned = players.map(p => streamOf(p));
        return players.map((p, i) => ({
                    player: p,
                    stream: owned[i]
                })).concat(streams.filter(st => owned.indexOf(st) < 0).map(st => ({
                    player: null,
                    stream: st
                })));
    }
    readonly property var entry: entries[current] ?? null
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio) // qmllint disable missing-property

    // The playback stream of a player, matched on application name/binary.
    function streamOf(p: var): var {
        if (!p)
            return null;
        const keys = [p.identity, p.desktopEntry, p.dbusName.replace("org.mpris.MediaPlayer2.", "").split(".")[0]].filter(s => s).map(s => String(s).toLowerCase());
        return streams.find(n => {
            const names = [n.properties["application.name"], n.properties["application.process.binary"], n.properties["application.id"]].filter(s => s).map(s => String(s).toLowerCase());
            return names.some(a => keys.some(k => a.includes(k) || k.includes(a)));
        }) ?? null;
    }

    function sinkOf(stream: var): var {
        if (!stream)
            return null;
        const target = String(stream.properties["target.object"] || stream.properties["node.target"] || "");
        return sinks.find(s => s.name === target || String(s.id) === target) ?? null;
    }

    function seek(p: var, s: real): void {
        if (p && p.canSeek)
            p.position = Math.max(0, Math.min(p.length || 1e9, p.position + s));
    }

    function volume(e: var, d: real): void {
        const st = e ? e.stream : null, p = e ? e.player : null;
        if (st && st.audio)
            st.audio.volume = Math.max(0, Math.min(1.5, st.audio.volume + d));
        else if (p && p.volumeSupported && p.canControl)
            p.volume = Math.max(0, Math.min(1, p.volume + d));
    }

    // Move the player's stream to the next sink (pipewire-pulse does the move).
    function nextOutput(e: var): void {
        const st = e ? e.stream : null;
        if (!st || sinks.length === 0)
            return;
        const cur = sinks.indexOf(sinkOf(st));
        const next = sinks[(cur + 1) % sinks.length];
        Quickshell.execDetached(["sh", "-c", 'idx=$(pactl -f json list sink-inputs | jq -r --arg id "$1" \'.[] | select(.properties["object.id"] == $id) | .index\' | head -1); [ -n "$idx" ] && pactl move-sink-input "$idx" "$2"', "sh", String(st.id), next.name]);
    }

    function key(name: string, count: int): bool {
        const e = entry, p = e ? e.player : null;
        if (!e)
            return false;
        if (name === "volume_up" || name === "volume_down")
            volume(e, (name === "volume_up" ? 0.05 : -0.05) * count);
        else if (!p)
            return false;
        else if (name === "play_pause" && p.canTogglePlaying)
            p.togglePlaying();
        else if (name === "prev_page" || name === "next_page")
            seek(p, (name === "prev_page" ? -30 : 30) * count);
        else if (name === "next_track" && p.canGoNext)
            p.next();
        else if (name === "prev_track" && p.canGoPrevious)
            p.previous();
        else
            return false;
        return true;
    }

    function activate(i: int): void {
        nextOutput(entries[i]);
    }

    function adjust(i: int, delta: int): void {
        if (entries[i] && entries[i].player)
            seek(entries[i].player, 5 * delta);
    }

    function time(s: real): string {
        const t = Math.max(0, Math.floor(s));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    width: Theme.s(440)
    count: entries.length
    hints: [
        {
            action: "play_pause",
            label: "play/pause"
        },
        {
            action: "left",
            label: "∓5 s"
        },
        {
            action: "prev_page",
            label: "∓30 s"
        },
        {
            action: "volume_up",
            label: "volume"
        },
        {
            action: "next_track",
            label: "next"
        },
        {
            action: "prev_track",
            label: "prev"
        },
        {
            action: "activate",
            label: "output device"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    PwObjectTracker {
        objects: root.streams.concat(root.sinks)
    }

    // MPRIS does not push position; poll while open.
    Timer {
        running: true
        repeat: true
        interval: 1000
        onTriggered: {
            for (const p of root.players)
                if (p.isPlaying)
                    p.positionChanged();
        }
    }

    PopupText {
        visible: root.entries.length === 0
        text: "Nothing playing"
        color: Theme.muted
    }

    Repeater {
        model: root.entries

        Card {
            id: card

            required property var modelData
            required property int index
            readonly property var player: modelData.player
            readonly property var stream: modelData.stream
            readonly property var sink: root.sinkOf(stream)
            readonly property string streamName: stream ? String(stream.properties["application.name"] || stream.description || stream.name) : ""

            width: root.width
            height: col.implicitHeight + 2 * padding
            selected: root.current === index

            MouseArea {
                anchors.fill: parent
                onClicked: root.current = card.index
            }

            Column {
                id: col

                width: parent.width
                spacing: 4

                Row {
                    width: parent.width
                    spacing: 10

                    PopupText {
                        text: String.fromCodePoint(!card.player ? 0xF057E : card.player.isPlaying ? 0xF03E4 : 0xF040A)
                        size: 6
                        color: Theme.primary
                        anchors.verticalCenter: parent.verticalCenter

                        MouseArea {
                            anchors.fill: parent
                            enabled: card.player !== null
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.player.togglePlaying()
                        }
                    }

                    Column {
                        width: parent.width - 40

                        PopupText {
                            width: parent.width
                            text: card.player ? (card.player.trackTitle || card.player.identity) : String(card.stream.properties["media.name"] || card.streamName)
                            elide: Text.ElideRight
                            font.bold: true
                        }

                        PopupText {
                            width: parent.width
                            text: card.player ? [card.player.trackArtist, card.player.identity].filter(s => s).join("  ·  ") : card.streamName
                            elide: Text.ElideRight
                            color: Theme.muted
                            size: -1
                        }
                    }
                }

                PopupSlider {
                    bleed: 0
                    width: parent.width
                    visible: card.player !== null && card.player.length > 0
                    glyph: ""
                    value: visible ? card.player.position / card.player.length : 0
                    detail: visible ? root.time(card.player.position) + " / " + root.time(card.player.length) : ""
                    dim: !visible || !card.player.canSeek
                    onMoved: v => {
                        if (card.player.canSeek && card.player.length > 0)
                            card.player.position = v * card.player.length;
                    }
                }

                PopupSlider {
                    bleed: 0
                    width: parent.width
                    visible: card.stream !== null || (card.player !== null && card.player.volumeSupported)
                    glyph: String.fromCodePoint(0xF057E)
                    value: card.stream && card.stream.audio ? Math.min(1, card.stream.audio.volume) : card.player ? card.player.volume : 0
                    onMoved: v => {
                        if (card.stream && card.stream.audio)
                            card.stream.audio.volume = v;
                        else if (card.player && card.player.canControl)
                            card.player.volume = v;
                    }
                }

                PopupRow {
                    bleed: 0
                    width: parent.width
                    visible: card.stream !== null
                    glyph: String.fromCodePoint(0xF04C3)
                    label: card.sink ? (card.sink.description || card.sink.name) : "Default output"
                    chevron: true
                    onClicked: root.nextOutput(card.modelData)
                }
            }
        }
    }
}
