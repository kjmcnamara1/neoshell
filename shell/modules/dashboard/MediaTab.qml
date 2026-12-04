pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import qs.theme

// Every MPRIS player. Inner: j/k choose a player, h/l previous/next track.
// Either level: Space play/pause, H/L ([ ]) seek ±10 s, +/- volume ±5 %.
DashTab {
    id: root

    readonly property var players: Mpris.players.values // qmllint disable missing-property
    property int sel: Math.max(0, players.findIndex(p => p.isPlaying))
    readonly property MprisPlayer player: players[Math.min(sel, players.length - 1)] ?? null

    function time(s: real): string {
        const t = Math.max(0, Math.floor(s));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    function key(action: string, inner: bool): void {
        const p = player;
        if (inner && action === "down")
            sel = Math.min(players.length - 1, sel + 1);
        else if (inner && action === "up")
            sel = Math.max(0, sel - 1);
        else if (!p)
            return;
        else if (inner && action === "left" && p.canGoPrevious)
            p.previous();
        else if (inner && action === "right" && p.canGoNext)
            p.next();
        else if (action === "play_pause" && p.canTogglePlaying)
            p.togglePlaying();
        else if ((action === "prev_page" || action === "next_page") && p.canSeek)
            p.seek(action === "prev_page" ? -10 : 10);
        else if ((action === "volume_up" || action === "volume_down") && p.volumeSupported && p.canControl)
            p.volume = Math.max(0, Math.min(1, p.volume + (action === "volume_up" ? 0.05 : -0.05)));
    }

    hints: [
        {
            action: "play_pause",
            label: "play/pause"
        },
        {
            action: "prev_page",
            label: "-10s"
        },
        {
            action: "next_page",
            label: "+10s"
        },
        {
            action: "volume_up",
            label: "vol"
        }
    ]

    // MPRIS does not push position; poll it while playing.
    Timer {
        running: root.player !== null && root.player.isPlaying
        repeat: true
        interval: 1000
        onTriggered: root.player.positionChanged()
    }

    DashText {
        anchors.centerIn: parent
        visible: root.players.length === 0
        text: "No media players"
        color: Theme.muted
        size: 2
    }

    Row {
        anchors.fill: parent
        spacing: 18
        visible: root.player !== null

        Column {
            width: 220
            spacing: 6

            Repeater {
                model: root.players

                Rectangle {
                    id: chip

                    required property MprisPlayer modelData
                    required property int index

                    width: parent.width
                    height: 38
                    radius: 8
                    color: root.sel === index ? Qt.alpha(Theme.accent, root.inner ? 0.28 : 0.14) : "transparent"
                    border.width: root.sel === index && root.inner ? 1 : 0
                    border.color: Theme.accent

                    DashText {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        text: String.fromCodePoint(chip.modelData.isPlaying ? 0xF040A : 0xF03E4) + "  " + chip.modelData.identity
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.sel = chip.index
                    }
                }
            }
        }

        Item {
            width: parent.width - 238
            height: parent.height

            Image {
                id: art

                width: Math.min(parent.width, parent.height - 130)
                height: width
                anchors.horizontalCenter: parent.horizontalCenter
                source: root.player ? root.player.trackArtUrl : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 512
                sourceSize.height: 512

                Rectangle {
                    anchors.fill: parent
                    visible: art.status !== Image.Ready
                    radius: 12
                    color: Qt.alpha(Theme.overlay, 0.4)

                    DashText {
                        anchors.centerIn: parent
                        text: String.fromCodePoint(0xF075A)
                        size: 40
                        color: Theme.muted
                    }
                }
            }

            Column {
                anchors.top: art.bottom
                anchors.topMargin: 12
                width: parent.width
                spacing: 4

                DashText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.player ? (root.player.trackTitle || root.player.identity) : ""
                    size: 4
                    font.bold: true
                }

                DashText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.player ? [root.player.trackArtist, root.player.trackAlbum].filter(s => s).join(" · ") : ""
                    color: Theme.muted
                }

                Bars {
                    width: parent.width
                    value: root.player && root.player.length > 0 ? root.player.position / root.player.length : 0
                }

                DashText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.player ? root.time(root.player.position) + " / " + root.time(root.player.length) + (root.player.volumeSupported ? "   vol " + Math.round(root.player.volume * 100) + "%" : "") : ""
                    color: Theme.muted
                    size: -1
                }
            }
        }
    }
}
