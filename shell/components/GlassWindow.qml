import QtQuick
import Quickshell
import Quickshell.Wayland

// Layer surface with compositor blur (ext-background-effect) behind `glass`.
// Namespace is neoshell:<module>; niri layer rules match on it. Popups and
// launchers set `shadow: Theme.shadow`: size the window `2 * shadow` larger and
// inset the panel by `shadow` (`inset`); input is then limited to the panel.
PanelWindow {
    id: root

    required property string module
    property GlassPanel glass: null
    property real shadow: 0
    readonly property real inset: shadow

    color: "transparent"
    WlrLayershell.namespace: "neoshell:" + module
    mask: shadow > 0 && glass ? panelRegion : null
    // The compositor blur cannot fade, so it shows only while the glass is
    // mostly opaque (GlassFade); it pops in and out half-way through.
    BackgroundEffect.blurRegion: Region {
        item: root.glass && root.glass.opacity > 0.5 ? root.glass : null
        radius: root.glass ? root.glass.radius : 0
    }

    Region {
        id: panelRegion

        item: root.glass
    }

    Binding {
        target: root.glass
        property: "shadow"
        value: root.shadow
        when: root.glass !== null && root.shadow > 0
    }
}
