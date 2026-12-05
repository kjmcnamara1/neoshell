import QtQuick
import qs.services
import qs.theme

// Camera: red while a program holds /dev/video*, slashed (red) while blocked
// (click; `nsh privacy toggleCamera`), otherwise hidden (muted on hover).
BarWidget {
    id: root

    idle: !Privacy.cameraInUse && !Privacy.cameraBlocked
    onTriggered: Privacy.setCamera(!Privacy.cameraBlocked)

    BarText {
        glyph: true
        text: String.fromCodePoint(Privacy.cameraBlocked ? 0xF05DF : 0xF0100) // camera-off / camera
        color: root.idle ? root.tint : Theme.urgent
    }
}
