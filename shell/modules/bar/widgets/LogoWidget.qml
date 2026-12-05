import QtQuick
import qs.config
import qs.services
import qs.theme

// Distro logo at the bar's left edge (`[bar] logo`, a Nerd Font glyph; Arch by
// default). Click opens the launcher, right click the power menu.
BarWidget {
    onTriggered: ShellState.launcherRequested("")
    onRightClicked: ShellState.launcherRequested("power")

    BarText {
        glyph: true
        text: Config.get("bar.logo", "")
        color: Theme.primary
        font.pixelSize: Theme.fontSize + 6
    }
}
