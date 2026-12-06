import QtQuick
import Quickshell

// LazyLoader for a GlassWindow that fades its glass in when `open` turns true
// and out before the window is destroyed when it turns false. Use `open`
// instead of `active`.
LazyLoader {
    id: root

    property bool open: false
    property bool closing: false
    property GlassFade fade: GlassFade {
        target: root.item ? (root.item as GlassWindow).glass : null
        onFinished: if (!root.open)
            root.closing = false
    }

    active: open || closing
    onItemChanged: if (item)
        fade.fadeIn()
    onOpenChanged: {
        if (open) {
            if (closing) { // reopened mid fade-out: turn back from where it is
                closing = false;
                fade.showing = true;
                fade.restart();
            }
        } else if (item && fade.target) {
            closing = true;
            fade.fadeOut();
        }
    }
}
