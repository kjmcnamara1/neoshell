//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.modules.shell
import qs.modules.demo
import qs.modules.osd
import qs.modules.bar

ShellRoot {
    // Singletons are created on first use; these own IPC targets (audio,
    // brightness), so create them even when no module uses them.
    readonly property var services: [Audio, Brightness]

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
        active: Config.get("modules.demo.enabled", false)

        Demo {}
    }
}
