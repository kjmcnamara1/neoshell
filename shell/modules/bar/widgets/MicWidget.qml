import QtQuick
import qs.services
import qs.theme

// Microphone: red while an app records, slashed (red) while blocked (click;
// `nsh privacy toggleMic`), otherwise hidden (muted on hover).
BarWidget {
    id: root

    idle: !Privacy.micInUse && !Privacy.micBlocked
    onTriggered: Privacy.setMic(!Privacy.micBlocked)

    BarText {
        glyph: true
        text: String.fromCodePoint(Privacy.micBlocked ? 0xF036D : 0xF036C) // microphone-off / microphone
        color: root.idle ? root.tint : Theme.urgent
    }
}
