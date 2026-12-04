//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.config
import qs.modules.shell
import qs.modules.demo

ShellRoot {
    ShellIpc {}

    LazyLoader {
        active: Config.get("modules.demo.enabled", false)

        Demo {}
    }
}
