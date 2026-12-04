import QtQuick
import QtTest
import "../../shell/modules/greeter/greeter.js" as G

TestCase {
    name: "Greeter"

    function test_parsePasswd() {
        const text = ["root:x:0:0::/root:/usr/bin/bash", "bin:x:1:1::/:/usr/bin/nologin", "kjm:x:1000:1000:Kevin M,,,:/home/kjm:/usr/bin/fish", "greeter:x:964:964::/var/lib/greeter:/usr/bin/nologin", "guest:x:1001:1001::/home/guest:/bin/false", "alice:x:1002:1002::/home/alice:/bin/bash", "nobody:x:65534:65534:Kernel Overflow User:/:/usr/bin/nologin", "# comment", "broken"].join("\n");
        const users = G.parsePasswd(text, 1000);
        compare(users.map(u => u.name), ["kjm", "alice"]);
        compare(users[0].display, "Kevin M");
        compare(users[1].display, "alice");
        compare(G.parsePasswd(text, 0).map(u => u.name), ["root", "kjm", "alice"]);
    }

    function test_parseDesktop() {
        const niri = G.parseDesktop("[Desktop Entry]\nName=Niri\nName[de]=Niri DE\nComment=A scrollable-tiling Wayland compositor\nExec=niri-session\nType=Application\nDesktopNames=niri\n", "/x/niri.desktop");
        compare(niri.name, "Niri");
        compare(niri.exec, "niri-session");
        compare(niri.desktopNames, "niri");
        compare(niri.file, "/x/niri.desktop");
        compare(G.parseDesktop("[Desktop Entry]\nName=X\nExec=x\nNoDisplay=true\n"), null);
        compare(G.parseDesktop("[Desktop Entry]\nName=X\nExec=x\nHidden=true\n"), null);
        compare(G.parseDesktop("[Desktop Entry]\nName=X\n"), null);
        // keys outside [Desktop Entry] are ignored
        compare(G.parseDesktop("[Desktop Action foo]\nName=Bad\nExec=bad\n[Desktop Entry]\nName=Good\nExec=good\n").exec, "good");
    }

    function test_splitExec() {
        compare(G.splitExec("niri-session"), ["niri-session"]);
        compare(G.splitExec("uwsm start -- hyprland.desktop"), ["uwsm", "start", "--", "hyprland.desktop"]);
        compare(G.splitExec("/usr/lib/plasma-dbus-run-session-if-needed /usr/bin/startplasma-wayland"), ["/usr/lib/plasma-dbus-run-session-if-needed", "/usr/bin/startplasma-wayland"]);
        compare(G.splitExec("sh -c \"echo \\\"hi there\\\"\" %U"), ["sh", "-c", "echo \"hi there\""]);
        compare(G.splitExec("  a   \"\"  b%%c "), ["a", "", "b%c"]);
        compare(G.splitExec(""), []);
    }

    function test_sessionEnv() {
        compare(G.sessionEnv({
            desktopNames: "KDE;"
        }), ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=KDE"]);
        compare(G.sessionEnv({
            desktopNames: "a;b"
        })[1], "XDG_CURRENT_DESKTOP=a:b");
        compare(G.sessionEnv({
            desktopNames: ""
        }), ["XDG_SESSION_TYPE=wayland"]);
    }

    function test_sortSessions() {
        const s = G.sortSessions([
            {
                name: "Plasma"
            },
            null,
            {
                name: "niri",
                exec: "first"
            },
            {
                name: "Hyprland"
            },
            {
                name: "niri",
                exec: "second"
            }
        ]);
        compare(s.map(x => x.name), ["Hyprland", "niri", "Plasma"]);
        compare(s[1].exec, "first");
    }

    function test_cycleAndIndex() {
        compare(G.cycle(3, 0, -1), 2);
        compare(G.cycle(3, 2, 1), 0);
        compare(G.cycle(0, 5, 1), 0);
        compare(G.indexOf([
            {
                name: "a"
            },
            {
                name: "b"
            }
        ], "name", "b"), 1);
        compare(G.indexOf([], "name", "b"), 0);
    }
}
