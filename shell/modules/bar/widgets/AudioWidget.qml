pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Default sink volume; wheel changes it by 5 %.
BarWidget {
    id: root

    readonly property bool ready: Audio.sink !== null && Audio.sink.ready && Audio.sink.audio !== null
    readonly property real volume: ready ? Audio.sink.audio.volume : 0
    readonly property bool muted: ready && Audio.sink.audio.muted

    onScrolled: steps => steps > 0 ? Audio.up(5) : Audio.down(5)

    popup: Component {
        AudioPopup {
            widget: root
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(root.muted || root.volume <= 0 ? 0xF0581 : root.volume < 0.34 ? 0xF057F : root.volume < 0.67 ? 0xF0580 : 0xF057E)
        color: root.muted ? Theme.muted : Theme.fg
    }

    BarText {
        text: Math.round(root.volume * 100) + "%"
        color: root.muted ? Theme.muted : Theme.fg
    }
}
