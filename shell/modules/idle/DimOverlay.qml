pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.theme

// The idle `dim` stage: a black overlay on every screen that fades in over the
// time left before the next stage and drops at once on activity. Takes no input.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property ShellScreen modelData
        readonly property real target: Idle.dimmed ? Config.get("idle.dimOpacity", 0.6) : 0

        screen: modelData
        visible: shade.opacity > 0.001 || Idle.dimmed
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "neoshell:dim"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        mask: Region {}

        Rectangle {
            id: shade

            anchors.fill: parent
            color: "black"
            opacity: 0
        }

        // Started by hand, not a Behavior: a Behavior's duration binding can
        // still hold the dim length when activity starts the fade back out.
        NumberAnimation {
            id: fade

            target: shade
            property: "opacity"
            easing.type: Easing.InOutQuad
        }

        onTargetChanged: {
            fade.stop();
            fade.to = target;
            fade.duration = Idle.dimmed ? Math.max(0, Idle.dimSeconds * 1000) : Theme.dur(150);
            fade.start();
        }
    }
}
