pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Pipewire
import qs.services
import qs.theme

// Output: volume (live meter over the fill), then output devices. Input: the
// same for the default source. Volume rows: h/l ±5 %, Enter mutes; device
// rows: Enter makes it the default.
BarPopup {
    id: root

    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio) // qmllint disable missing-property
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio && !String(n.name).endsWith(".monitor")) // qmllint disable missing-property
    readonly property int inputRow: 1 + sinks.length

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

    function adjust(i: int, delta: int): void {
        const n = node(i);
        if (n && n.audio)
            n.audio.volume = Math.max(0, Math.min(1.5, n.audio.volume + 0.05 * delta));
    }

    width: 400
    count: 2 + sinks.length + sources.length
    hints: [
        {
            action: "down",
            label: "move"
        },
        {
            action: "left",
            label: "volume"
        },
        {
            action: "activate",
            label: "mute / default"
        },
        {
            action: "close",
            label: "close"
        }
    ]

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

    PopupText {
        text: "OUTPUT"
        size: -2
        color: Theme.muted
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

    PopupText {
        text: "INPUT"
        size: -2
        color: Theme.muted
        topPadding: 6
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
