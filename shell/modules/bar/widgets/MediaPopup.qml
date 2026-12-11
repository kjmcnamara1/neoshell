pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.config
import qs.services
import qs.theme

// Every playback source as a card: MPRIS players first, then PipeWire
// playback streams no player owns (games, browsers without MPRIS, …) that were
// audible lately or are muted. MediaStreams pairs players with streams. j/k
// selects one. Space play/pause, h/l seek ∓5 s, H/L ∓30 s, n/p next/previous
// track (players), +/- volume, m mutes its stream, Enter (or l on the list)
// lists every output device, Enter on one moves its audio there, h closes the
// list. Volume is the source's PipeWire stream when found, else MPRIS.
BarPopup {
    id: root

    readonly property bool localOnly: Config.get("bar.mediaLocalOnly", true)
    readonly property var players: {
        const all = Mpris.players.values; // qmllint disable missing-property
        return localOnly ? all.filter(p => !MediaStreams.isRemote(p)) : all;
    }
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio) // qmllint disable missing-property
    // [{player (or null), stream (or null)}]
    readonly property var entries: {
        const owned = players.map(p => MediaStreams.streamOf(p));
        return players.map((p, i) => ({
                    player: p,
                    stream: owned[i]
                })).concat(streams.filter(st => owned.indexOf(st) < 0 && MediaStreams.shown(st)).map(st => ({
                    player: null,
                    stream: st
                })));
    }
    property var expanded: null // player (or stream) whose output list is open
    // [{entry: index into entries, sink: null for the card, else an output row}]
    readonly property var rows: {
        const out = [];
        entries.forEach((e, i) => {
            out.push({
                entry: i,
                sink: null
            });
            if ((e.player ?? e.stream) === expanded)
                for (const s of outputs)
                    out.push({
                        entry: i,
                        sink: s
                    });
        });
        return out;
    }
    readonly property var row: rows[current] ?? null
    readonly property var entry: row ? entries[row.entry] : null
    readonly property var sinks: MediaStreams.sinks
    readonly property var outputs: ["default"].concat(sinks) // "default": follow the default sink

    function outName(o: var): string {
        return o === "default" ? "default" : o.name;
    }

    function rowOf(i: int): int {
        return rows.findIndex(r => r.entry === i && !r.sink);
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

    function mute(e: var): void {
        if (e && e.stream && e.stream.audio)
            e.stream.audio.muted = !e.stream.audio.muted;
    }

    function toggleOutputs(i: int): void {
        const e = entries[i], k = e ? e.player ?? e.stream : null;
        if (!k)
            return;
        expanded = expanded === k ? null : k;
        // Opening lands on the current output; closing returns to the card.
        const now = MediaStreams.outputOf(e.player, e.stream);
        current = rowOf(i) + 1 + (expanded ? outputs.findIndex(o => outName(o) === now) : -1);
    }

    function key(name: string, count: int): bool {
        const e = entry, p = e ? e.player : null;
        if (!e)
            return false;
        if (name === "volume_up" || name === "volume_down")
            volume(e, (name === "volume_up" ? 0.05 : -0.05) * count);
        else if (name === "mute")
            mute(e);
        else if (name === "left" && row.sink)
            toggleOutputs(row.entry);
        else if (name === "right" && row.sink)
            activate(current);
        else if (row.sink)
            return false;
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
        const r = rows[i];
        if (!r)
            return;
        if (r.sink)
            MediaStreams.choose(entries[r.entry].player, entries[r.entry].stream, outName(r.sink));
        toggleOutputs(r.entry);
    }

    function adjust(i: int, delta: int): void {
        const r = rows[i], p = r && !r.sink ? entries[r.entry].player : null;
        if (p)
            seek(p, 5 * delta);
    }

    function time(s: real): string {
        const t = Math.max(0, Math.floor(s));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    width: Theme.s(400)
    count: rows.length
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
            action: "mute",
            label: "mute"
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
            label: "outputs"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    PwObjectTracker {
        objects: root.streams.concat(root.sinks)
    }

    // Whether streams follow the default sink lives in PipeWire metadata; poll while open.
    Timer {
        running: true
        repeat: true
        interval: 3000
        triggeredOnStart: true
        onTriggered: MediaStreams.refreshPins()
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
            readonly property string output: MediaStreams.outputOf(player, stream) // "default", a sink name or ""
            readonly property var sink: root.sinks.find(n => n.name === output) ?? (output === "default" ? Pipewire.defaultAudioSink : null)
            readonly property string streamName: stream ? String(stream.properties["application.name"] || stream.description || stream.name) : ""
            readonly property int row: root.rowOf(index)
            readonly property string artUrl: {
                const u = player ? String(player.trackArtUrl || "") : "";
                return u.startsWith("/") ? "file://" + u : u;
            }

            width: root.width
            height: col.implicitHeight + 2 * padding
            selected: root.current === row

            MouseArea {
                anchors.fill: parent
                onClicked: root.current = card.row
            }

            Column {
                id: col

                width: parent.width
                spacing: 4

                Row {
                    id: headerRow

                    width: parent.width
                    spacing: 10

                    PopupText {
                        id: playGlyph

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
                        width: headerRow.width - playGlyph.width - headerRow.spacing - (artBox.visible ? artBox.width + headerRow.spacing : 0)
                        anchors.verticalCenter: parent.verticalCenter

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

                    Item {
                        id: artBox

                        visible: artImg.status === Image.Ready
                        height: Theme.s(42)
                        width: artImg.implicitWidth > artImg.implicitHeight * 1.2 ? Theme.s(68) : Theme.s(42)
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            id: artMask

                            anchors.fill: parent
                            radius: Theme.s(6)
                            visible: false
                            layer.enabled: true
                        }

                        Image {
                            id: artImg

                            anchors.fill: parent
                            source: card.artUrl
                            sourceSize: Qt.size(160, 160)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            visible: false
                        }

                        MultiEffect {
                            anchors.fill: parent
                            source: artImg
                            maskEnabled: true
                            maskSource: artMask
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: artMask.radius
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.alpha(Theme.fg, Theme.glassBorder)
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
                    glyph: String.fromCodePoint(dim ? 0xF0581 : 0xF057E)
                    dim: card.stream !== null && card.stream.audio !== null && card.stream.audio.muted
                    value: card.stream && card.stream.audio ? Math.min(1, card.stream.audio.volume) : card.player ? card.player.volume : 0
                    onClicked: root.mute(card.modelData)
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
                    visible: card.stream !== null || card.player !== null
                    glyph: String.fromCodePoint(0xF04C3)
                    readonly property string sinkName: card.sink ? (card.sink.description || card.sink.nickname || card.sink.name) : ""

                    label: card.output === "default" || !sinkName ? "Default output" + (sinkName ? "  ·  " + sinkName : "") : sinkName
                    chevron: true
                    onClicked: root.toggleOutputs(card.index)
                }

                Repeater {
                    model: (card.player ?? card.stream) === root.expanded ? root.outputs : []

                    PopupRow {
                        required property var modelData
                        required property int index
                        readonly property var node: modelData === "default" ? Pipewire.defaultAudioSink : modelData
                        readonly property string nodeName: node ? (node.description || node.nickname || node.name) : ""

                        bleed: 0
                        indent: 24
                        glyph: String.fromCodePoint(0xF04C3)
                        label: modelData === "default" ? "Default output" + (nodeName ? "  ·  " + nodeName : "") : nodeName
                        active: root.outName(modelData) === card.output
                        detail: active ? "current" : ""
                        selected: root.current === card.row + 1 + index
                        onClicked: root.activate(card.row + 1 + index)
                    }
                }
            }
        }
    }
}
