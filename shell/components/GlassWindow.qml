import QtQuick
import Quickshell
import Quickshell.Wayland

// Layer surface with compositor blur (ext-background-effect) behind `glass`.
// Namespace is neoshell:<module>; niri layer rules match on it.
PanelWindow {
    id: root

    required property string module
    property GlassPanel glass: null

    color: "transparent"
    WlrLayershell.namespace: "neoshell:" + module
    BackgroundEffect.blurRegion: Region {
        item: root.glass
        radius: root.glass ? root.glass.radius : 0
    }
}
