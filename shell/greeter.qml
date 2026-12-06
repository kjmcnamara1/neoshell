//@ pragma IconTheme Papirus
// greetd greeter entrypoint (spec §8.11): `qs -p <tree>/shell/greeter.qml`
// inside the greeter's niri (greeter/niri.kdl). Runs as user `greeter`: only
// pacman binaries (lint guard tests/test_auth_lint.sh). NEOSHELL_GREETER_MOCK=1
// (or no greetd socket) accepts the password `test` and only logs launches.
import Quickshell
import qs.modules.greeter

ShellRoot {
    Greeter {}
}
