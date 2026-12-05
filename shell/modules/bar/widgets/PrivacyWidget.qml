import QtQuick
import qs.services
import qs.theme

// Mic / camera in use: red glyphs. Blocked (click; `nsh privacy toggle`):
// slashed glyphs stay visible until unblocked. Otherwise hidden (muted on hover).
BarWidget {
    id: root

    idle: !Privacy.inUse && !Privacy.blocked
    onTriggered: Privacy.setBlocked(!Privacy.blocked)

    BarText {
        glyph: true
        visible: root.idle || Privacy.blocked || Privacy.micInUse
        // microphone-off / microphone
        text: String.fromCodePoint(Privacy.blocked ? 0xF036D : 0xF036C)
        color: root.idle ? root.tint : Theme.urgent
    }

    BarText {
        glyph: true
        visible: root.idle || Privacy.blocked || Privacy.cameraInUse
        // camera-off / camera
        text: String.fromCodePoint(Privacy.blocked ? 0xF05DF : 0xF0100)
        color: root.idle ? root.tint : Theme.urgent
    }
}
