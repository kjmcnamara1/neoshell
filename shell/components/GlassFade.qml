import QtQuick
import qs.theme

// A quick fade + slight scale of a glass panel as its surface appears
// (`showing` true) or before it goes away (`showing` false; act on finished).
// Used by GlassLoader and the bar popup. `theme.animations = false` makes it
// instant.
ParallelAnimation {
    id: root

    property Item target: null
    property bool showing: true
    readonly property real fromScale: 0.96

    // Put the target at the start of the fade-in, then play it.
    function fadeIn(): void {
        if (!target)
            return;
        target.opacity = 0;
        target.scale = fromScale;
        showing = true;
        restart();
    }

    function fadeOut(): void {
        showing = false;
        restart();
    }

    NumberAnimation {
        target: root.target
        property: "opacity"
        to: root.showing ? 1 : 0
        duration: Theme.dur(root.showing ? 120 : 90)
        easing.type: root.showing ? Easing.OutCubic : Easing.InCubic
    }
    NumberAnimation {
        target: root.target
        property: "scale"
        to: root.showing ? 1 : root.fromScale
        duration: Theme.dur(root.showing ? 120 : 90)
        easing.type: root.showing ? Easing.OutCubic : Easing.InCubic
    }
}
