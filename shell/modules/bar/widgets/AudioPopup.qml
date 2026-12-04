pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Pipewire
import qs.services

// Item 0: volume slider (h/l ±5 %, Enter mutes). Then output devices; Enter
// makes one the default sink.
BarPopup {
    id: root

    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio) // qmllint disable missing-property

    function activate(i: int): void {
        if (i === 0)
            Audio.mute();
        else if (sinks[i - 1])
            Pipewire.preferredDefaultAudioSink = sinks[i - 1];
    }

    function adjust(i: int, delta: int): void {
        if (i === 0)
            delta > 0 ? Audio.up(5) : Audio.down(5);
    }

    count: 1 + sinks.length
    hints: [
        {
            action: "down",
            label: "move"
        },
        {
            action: "left",
            label: "−5 %"
        },
        {
            action: "right",
            label: "+5 %"
        },
        {
            action: "activate",
            label: "mute / select"
        },
        {
            action: "close",
            label: "back"
        }
    ]

    PopupSlider {
        glyph: String.fromCodePoint(root.widget.muted ? 0xF0581 : 0xF057E)
        value: root.widget.volume
        dim: root.widget.muted
        selected: root.current === 0
        onMoved: v => {
            if (root.widget.ready)
                Audio.sink.audio.volume = v;
        }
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
}
