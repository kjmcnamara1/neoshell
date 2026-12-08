import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.theme

// Distro logo at the bar's left edge (`[bar] logo`, a Nerd Font glyph; Arch by
// default). Click opens the launcher, right click the power menu (the
// launcher's `@` mode when [modules.powermenu] is off), middle click niri's
// overview.
BarWidget {
    onTriggered: ShellState.launcherRequested("")
    onRightClicked: {
        if (Config.get("modules.powermenu.enabled", true))
            ShellState.powerMenuRequested();
        else
            ShellState.launcherRequested("power");
    }
    onMiddleClicked: Quickshell.execDetached(["niri", "msg", "action", "toggle-overview"])

    BarText {
        glyph: true
        text: Config.get("bar.logo", "")
        color: Theme.primary
        font.pixelSize: Theme.fontSize + 6
    }
}
