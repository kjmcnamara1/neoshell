import QtQuick
import qs.services
import qs.theme

// Output volume as a glyph only; wheel ±5 %, right click mutes, click opens
// devices, volumes and meters.
BarWidget {
    id: root

    readonly property bool ready: Audio.sink !== null && Audio.sink.ready && Audio.sink.audio !== null
    readonly property real volume: ready ? Audio.sink.audio.volume : 0
    readonly property bool muted: ready && Audio.sink.audio.muted

    ownsWheel: true
    onScrolled: steps => steps > 0 ? Audio.up(5) : Audio.down(5)
    onRightClicked: Audio.mute()

    popup: Component {
        AudioPopup {}
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(root.muted || root.volume <= 0 ? 0xF0581 : root.volume < 0.34 ? 0xF057F : root.volume < 0.67 ? 0xF0580 : 0xF057E)
        color: root.muted ? Theme.muted : Theme.fg
    }
}
