import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.theme

// Distro logo at the bar's left edge (`[bar] logo`, a Nerd Font glyph; Arch by
// default). Click opens the launcher, right click the power menu, middle
// click niri's overview.
BarWidget {
    onTriggered: ShellState.launcherRequested("")
    onRightClicked: ShellState.launcherRequested("power")
    onMiddleClicked: Quickshell.execDetached(["niri", "msg", "action", "toggle-overview"])

    BarText {
        glyph: true
        text: Config.get("bar.logo", "")
        color: Theme.primary
        font.pixelSize: Theme.fontSize + 6
    }
}
