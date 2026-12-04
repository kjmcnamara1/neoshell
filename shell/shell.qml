//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.theme

ShellRoot {
    Component.onCompleted: console.info("neoshell starting; config", Paths.configFile, "theme", Theme.name, "state loaded", ShellState.loaded)
}
