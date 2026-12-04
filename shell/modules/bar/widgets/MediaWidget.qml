pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import qs.theme

// Active MPRIS player (the first playing one, else the first); hidden when none.
BarWidget {
    id: root

    readonly property MprisPlayer player: {
        const all = Mpris.players.values; // qmllint disable missing-property
        return all.find(p => p.isPlaying) ?? all[0] ?? null;
    }

    shown: player !== null

    popup: Component {
        MediaPopup {
            widget: root
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(root.player && root.player.isPlaying ? 0xF040A : 0xF03E4) // play / pause
        color: Theme.accent
    }

    BarText {
        width: Math.min(implicitWidth, 260)
        text: root.player ? [root.player.trackArtist, root.player.trackTitle || root.player.identity].filter(s => s).join(" – ") : ""
    }
}
