pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import qs.theme

// Track info + position (item 0, h/l seek ±5 s) + previous / play-pause / next.
BarPopup {
    id: root

    readonly property MprisPlayer player: widget ? widget.player : null
    readonly property var buttons: [
        {
            glyph: 0xF04AE,
            label: "Previous",
            run: () => player.previous(),
            enabled: player && player.canGoPrevious
        },
        {
            glyph: player && player.isPlaying ? 0xF03E4 : 0xF040A,
            label: player && player.isPlaying ? "Pause" : "Play",
            run: () => player.togglePlaying(),
            enabled: player && player.canTogglePlaying
        },
        {
            glyph: 0xF04AD,
            label: "Next",
            run: () => player.next(),
            enabled: player && player.canGoNext
        }
    ]

    function activate(i: int): void {
        if (!player)
            return;
        if (i === 0)
            player.togglePlaying();
        else if (buttons[i - 1].enabled)
            buttons[i - 1].run();
    }

    function adjust(i: int, delta: int): void {
        if (i === 0 && player && player.canSeek)
            player.seek(5 * delta);
    }

    function time(s: real): string {
        const t = Math.max(0, Math.floor(s));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    count: player ? 1 + buttons.length : 0
    hints: [
        {
            action: "down",
            label: "move"
        },
        {
            action: "left",
            label: "seek −5 s"
        },
        {
            action: "right",
            label: "+5 s"
        },
        {
            action: "activate",
            label: "select"
        },
        {
            action: "close",
            label: "back"
        }
    ]

    // MPRIS does not push position; poll it while visible and playing.
    Timer {
        running: root.player !== null && root.player.isPlaying
        repeat: true
        interval: 1000
        onTriggered: root.player.positionChanged()
    }

    Text {
        width: parent.width
        text: root.player ? (root.player.trackTitle || root.player.identity) : "No player"
        elide: Text.ElideRight
        color: Theme.fg
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 1
        font.bold: true
    }

    Text {
        width: parent.width
        visible: text !== ""
        text: root.player ? [root.player.trackArtist, root.player.trackAlbum].filter(s => s).join(" · ") : ""
        elide: Text.ElideRight
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        bottomPadding: 4
    }

    PopupSlider {
        visible: root.player !== null
        glyph: String.fromCodePoint(0xF075A) // music
        value: root.player && root.player.length > 0 ? root.player.position / root.player.length : 0
        detail: root.player ? root.time(root.player.position) + " / " + root.time(root.player.length) : ""
        dim: !(root.player && root.player.canSeek)
        selected: root.current === 0
        onMoved: v => {
            if (root.player && root.player.canSeek && root.player.length > 0)
                root.player.position = v * root.player.length;
        }
        onClicked: root.activate(0)
    }

    Repeater {
        model: root.player ? root.buttons : []

        PopupRow {
            required property var modelData
            required property int index

            glyph: String.fromCodePoint(modelData.glyph)
            label: modelData.label
            dim: !modelData.enabled
            selected: root.current === index + 1
            onClicked: root.activate(index + 1)
        }
    }
}
