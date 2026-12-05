pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import qs.config
import qs.services
import qs.theme

// Active MPRIS player (the first playing one, else the first); hidden when
// none. Play/pause glyph (click toggles), the first `[bar] mediaTitle`
// characters of the title, then cava bars (flat when paused or muted). Click
// elsewhere opens every player with seek, volume and output device.
BarWidget {
    id: root

    readonly property MprisPlayer player: {
        const all = Mpris.players.values; // qmllint disable missing-property
        return all.find(p => p.isPlaying) ?? all[0] ?? null;
    }
    readonly property int titleChars: Config.get("bar.mediaTitle", 10)
    readonly property string title: player ? (player.trackTitle || player.identity) : ""
    readonly property bool sinkMuted: Audio.sink !== null && Audio.sink.audio !== null && Audio.sink.audio.muted

    shown: player !== null

    popup: Component {
        MediaPopup {}
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(root.player && root.player.isPlaying ? 0xF03E4 : 0xF040A) // pause / play
        color: Theme.primary

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.player && root.player.canTogglePlaying)
                root.player.togglePlaying()
        }
    }

    BarText {
        text: root.title.length > root.titleChars ? root.title.slice(0, root.titleChars).trim() + "…" : root.title
    }

    CavaBars {
        anchors.verticalCenter: parent.verticalCenter
        active: root.player !== null && root.player.isPlaying && !root.sinkMuted && root.visible
        maxHeight: Math.round((root.bar ? root.bar.barHeight : 40) * 0.4)
    }
}
