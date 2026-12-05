pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Item 0: manual temperature (h/l ±100 K, Enter toggles). Then the modes.
BarPopup {
    id: root

    readonly property var modes: ["auto", "manual", "off"]

    function activate(i: int): void {
        if (i === 0)
            Gamma.toggle();
        else
            Gamma.setMode(modes[i - 1]);
    }

    function adjust(i: int, delta: int): void {
        if (i === 0)
            Gamma.setTemp(Gamma.temp + 100 * delta);
    }

    count: 1 + modes.length
    hints: [
        {
            action: "down",
            label: "move"
        },
        {
            action: "left",
            label: "−100 K"
        },
        {
            action: "right",
            label: "+100 K"
        },
        {
            action: "activate",
            label: "toggle / select"
        },
        {
            action: "close",
            label: "back"
        }
    ]

    PopupSlider {
        glyph: String.fromCodePoint(0xF0594)
        value: (Gamma.temp - 1000) / 5500
        detail: Gamma.temp + " K"
        dim: Gamma.mode !== "manual"
        selected: root.current === 0
        onMoved: v => Gamma.setTemp(Math.round((1000 + v * 5500) / 100) * 100)
        onClicked: Gamma.toggle()
    }

    Repeater {
        model: root.modes

        PopupRow {
            required property string modelData
            required property int index

            glyph: String.fromCodePoint(modelData === "auto" ? 0xF0599 : modelData === "manual" ? 0xF0594 : 0xF0425)
            label: modelData
            active: Gamma.mode === modelData
            detail: modelData === "auto" ? Gamma.autoSource : ""
            selected: root.current === index + 1
            onClicked: root.activate(index + 1)
        }
    }

    PopupText {
        width: root.width
        wrapMode: Text.Wrap
        visible: Gamma.mode !== "off" && Gamma.mode !== "unavailable"
        text: Gamma.problem !== "" ? "Not applied: " + Gamma.problem : Gamma.appliedTemp > 0 ? "Now " + Gamma.appliedTemp + " K" + (Gamma.appliedTemp >= 6400 ? " (daytime: no tint until sunset)" : "") : "Starting…"
        color: Gamma.problem !== "" ? Theme.urgent : Theme.muted
        size: -1
    }
}
