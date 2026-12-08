pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import Quickshell.Services.Pipewire
import qs.services

// Output: volume (live meter over the fill), then output devices. Input: the
// same for the default source. Volume rows: h/l ±5 %, Enter mutes; device
// rows: Enter makes it the default.
BarPopup {
    id: root

    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio) // qmllint disable missing-property
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio && !String(n.name).endsWith(".monitor")) // qmllint disable missing-property
    readonly property int inputRow: 1 + sinks.length
    readonly property bool outMuted: !Audio.sink || !Audio.sink.audio || Audio.sink.audio.muted
    readonly property bool inMuted: !Audio.source || !Audio.source.audio || Audio.source.audio.muted

    function node(i: int): var {
        return i === 0 ? Audio.sink : i === inputRow ? Audio.source : null;
    }

    function activate(i: int): void {
        if (i === 0)
            Audio.mute();
        else if (i === inputRow)
            Audio.micMute();
        else if (i < inputRow)
            Pipewire.preferredDefaultAudioSink = sinks[i - 1];
        else
            Pipewire.preferredDefaultAudioSource = sources[i - inputRow - 1];
    }

    // Mute or unmute input and output together: sound is "on" when neither is muted.
    function toggleAll(): void {
        const on = !outMuted && !inMuted;
        if (Audio.sink && Audio.sink.audio)
            Audio.sink.audio.muted = on;
        if (Audio.source && Audio.source.audio)
            Audio.source.audio.muted = on;
    }

    function key(name: string, count: int): bool {
        if (name !== "toggle")
            return false;
        toggleAll();
        return true;
    }

    function adjust(i: int, delta: int): void {
        const n = node(i);
        if (n && n.audio)
            n.audio.volume = Math.max(0, Math.min(1.5, n.audio.volume + 0.05 * delta));
    }

    width: Theme.s(360)
    headerIds: ["toggle"]
    headerLabels: ({
            toggle: "mute all"
        })
    function headerActivate(id: string): void {
        toggleAll();
    }
    count: 2 + sinks.length + sources.length
    hints: {
        const slider = current === 0 || current === inputRow;
        return [
            {
                action: "down",
                label: "move"
            }
        ].concat(slider ? [
            {
                action: "left",
                label: "volume"
            }
        ] : []).concat([
            {
                action: "activate",
                label: slider ? "mute" : "set default"
            },
            {
                action: "toggle",
                label: "mute all"
            },
            {
                action: "close",
                label: "close"
            }
        ]);
    }

    PwObjectTracker {
        objects: root.sinks.concat(root.sources)
    }

    PwNodePeakMonitor {
        id: outPeak

        node: Audio.sink
        enabled: true
    }

    PwNodePeakMonitor {
        id: inPeak

        node: Audio.source
        enabled: true
    }

    PopupHeader {
        glyph: String.fromCodePoint(root.outMuted ? 0xF0581 : 0xF057E)
        glyphColor: root.outMuted && root.inMuted ? Theme.muted : Theme.primary
        title: "Sound"
        status: (Audio.sink ? (root.outMuted ? "Muted" : Math.round(Audio.sink.audio.volume * 100) + "%") : "No output") + "  ·  " + (Audio.source ? (root.inMuted ? "Mic muted" : "Mic " + Math.round(Audio.source.audio.volume * 100) + "%") : "No mic")
        toggle: !root.outMuted && !root.inMuted ? 1 : 0
        selected: root.hid === "toggle"
        onToggled: root.toggleAll()
    }

    PopupSection {
        text: "OUTPUT"
        first: true
    }

    VolumeRow {
        pw: Audio.sink
        peak: outPeak.peak
        selected: root.current === 0
        glyph: String.fromCodePoint(dim ? 0xF0581 : 0xF057E)
        onClicked: Audio.mute()
    }

    Repeater {
        model: root.sinks

        PopupRow {
            required property PwNode modelData
            required property int index

            glyph: String.fromCodePoint(0xF04C3) // speaker
            label: modelData.description || modelData.nickname || modelData.name
            active: Audio.sink === modelData
            detail: active ? "default" : ""
            selected: root.current === index + 1
            onClicked: root.activate(index + 1)
        }
    }

    PopupSection {
        text: "INPUT"
    }

    VolumeRow {
        pw: Audio.source
        peak: inPeak.peak
        selected: root.current === root.inputRow
        glyph: String.fromCodePoint(dim ? 0xF036D : 0xF036C)
        onClicked: Audio.micMute()
    }

    Repeater {
        model: root.sources

        PopupRow {
            required property PwNode modelData
            required property int index

            glyph: String.fromCodePoint(0xF036C) // microphone
            label: modelData.description || modelData.nickname || modelData.name
            active: Audio.source === modelData
            detail: active ? "default" : ""
            selected: root.current === root.inputRow + index + 1
            onClicked: root.activate(root.inputRow + index + 1)
        }
    }
}
