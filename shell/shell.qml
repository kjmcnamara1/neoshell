//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.modules.shell
import qs.modules.demo
import qs.modules.osd
import qs.modules.bar
import qs.modules.launcher
import qs.modules.screenshot
import qs.modules.colorpicker

ShellRoot {
    // Singletons are created on first use; these own IPC targets (audio,
    // brightness, location, weather, ai, clipboard), so create them even when no
    // module uses them.
    readonly property var services: [Audio, Brightness, Location, Weather, Ai, Clipboard]

    ShellIpc {}

    LazyLoader {
        active: Config.get("modules.osd.enabled", true)

        Osd {}
    }

    LazyLoader {
        active: Config.get("modules.bar.enabled", true)

        Bar {}
    }

    LazyLoader {
        active: Config.get("modules.launcher.enabled", true)

        Launcher {}
    }

    LazyLoader {
        active: Config.get("modules.screenshot.enabled", true)

        Screenshot {}
    }

    LazyLoader {
        active: Config.get("modules.colorpicker.enabled", true)

        ColorPicker {}
    }

    LazyLoader {
        active: Config.get("modules.demo.enabled", false)

        Demo {}
    }
}
