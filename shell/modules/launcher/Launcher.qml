pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.theme
import qs.services
import qs.components
import "launcher.js" as L
import "providers/registry.js" as Registry
import "providers/keys.js" as KeysProvider

// Spotlight launcher on the focused output. The query's prefix picks a provider
// (providers/registry.js); launcher.js holds the tested logic.
// nsh launcher toggle | open <query> | mode <apps|run|calc|windows|files|unicode|compose|keys|clipboard|colors> | resume | close
Scope {
    id: root

    property bool shown: false
    property string startText: ""
    property string query: ""
    // The text (prefix included) the launcher last closed with, for `resume`.
    property string lastText: ""
    property ShellScreen screen: null

    // Query state: the routed provider and the result store (stale async drops).
    readonly property bool spotlight: Config.get("launcher.spotlight", false)
    readonly property var providers: Registry.providers(spotlight, Config.get("launcher.spotlightSources", ["apps", "windows", "files"]))
    property var route: L.route("", providers)
    property var store: L.results()
    // `l` on an app: its desktop actions replace the list until `h`.
    property var subItems: null
    readonly property var items: subItems ?? store.items

    property var frecency: ({})
    property var unicode: []
    property bool unicodeWanted: false
    property var binds: []
    // Compose sequences (nsh-compose), read on first `+` after each open.
    property var compose: []
    property bool composeLoaded: false
    property var jobs: ({})
    // `X` arms, a second `X` wipes the clipboard history; anything else disarms.
    property bool wipeArmed: false
    // Row to restore after a delete replaces the list.
    property int keepIndex: -1

    readonly property var terminal: Terminal.argv

    signal restarted

    function show(text: string): void {
        startText = text;
        subItems = null;
        if (shown) {
            restarted(); // already open: switch mode in place
            return;
        }
        screen = Compositor.focusedScreen();
        bindsProc.running = true;
        composeLoaded = false;
        shown = true;
    }

    function hide(): void {
        if (shown)
            lastText = query;
        shown = false;
        subItems = null;
        wipeArmed = false;
        for (const k of Object.keys(jobs))
            stopJob(k);
    }

    // Keybind/IPC entry for a mode: closes the launcher when that mode is
    // already showing, otherwise opens or switches to it.
    function toggleMode(name: string): void {
        const p = name ? L.byName(providers, name) : L.route("", providers).provider;
        if (shown && p && route.provider === p && !subItems)
            hide();
        else
            show(modeText(name));
    }

    function modeText(name: string): string {
        const p = L.byName(root.providers, name);
        return p ? p.prefix[0] + (p.prefix[0] ? " " : "") : "";
    }

    function stopJob(key: string): void {
        const old = jobs[key];
        if (!old)
            return;
        delete jobs[key];
        old.callback = null;
        old.running = false;
    }

    function context(gen: int): var {
        return {
            apps: DesktopEntries.applications.values // qmllint disable missing-property
            ,
            windows: Compositor.windows,
            unicode: root.unicode,
            binds: root.binds,
            compose: root.compose,
            colors: ShellState.get("colorHistory", []),
            frecency: root.frecency,
            pins: root.pinsFor(root.route.provider),
            now: Date.now(),
            home: Paths.home,
            shell: Paths.env("SHELL", "/bin/sh"),
            terminal: root.terminal,
            deliver: items => root.store = L.deliver(root.store, gen, root.withPins(items)),
            run: (key, argv, cb) => {
                root.stopJob(key);
                const job = jobComponent.createObject(root, {
                    key: key,
                    command: argv,
                    callback: cb
                });
                root.jobs[key] = job;
                job.running = true;
            },
            exec: argv => Quickshell.execDetached(argv),
            copy: text => Quickshell.clipboardText = text,
            launched: id => {
                root.frecency = L.bump(root.frecency, id, Date.now());
                frecencyFile.setText(JSON.stringify(root.frecency));
            },
            focusWindow: id => Compositor.focusWindow(id),
            clip: Clipboard.helper
        };
    }

    // New query text: bump the generation now, run the provider now or after
    // its debounce.
    function search(text: string): void {
        query = text;
        subItems = null;
        wipeArmed = false;
        const prev = route.provider;
        route = L.route(text, providers);
        store = L.begin(store, route.provider === prev);
        if (route.provider.name === "unicode" && !unicodeWanted)
            unicodeWanted = true;
        if (route.provider.name === "compose" && !composeLoaded && !composeProc.running) {
            composeLoaded = true;
            composeProc.running = true;
        }
        if (route.provider.debounce) {
            debounce.interval = route.provider.debounce;
            debounce.restart();
        } else {
            debounce.stop();
            runQuery();
        }
    }

    function runQuery(): void {
        const gen = store.gen;
        const res = route.provider.query(route.query, context(gen));
        if (res !== null)
            store = L.deliver(store, gen, withPins(res));
    }

    // Favourites per provider (apps, unicode): ShellState `launcherPins`,
    // { <provider>: [item id, …] }. P / Ctrl+s toggles; pinned rows list first.
    readonly property var pins: ShellState.get("launcherPins", ({}))

    function pinsFor(p: var): var {
        return p && p.pinnable ? (pins[p.name] ?? []) : [];
    }

    function withPins(items: var): var {
        return route.provider.pinnable ? L.pinFirst(items, pinsFor(route.provider)) : items;
    }

    function togglePin(index: int): void {
        const it = items[index];
        if (!it || subItems || !route.provider.pinnable)
            return;
        const next = Object.assign({}, pins);
        next[route.provider.name] = L.togglePin(pinsFor(route.provider), it.id);
        ShellState.set("launcherPins", next);
        const gen = store.gen;
        const res = route.provider.query(route.query, context(gen));
        if (res === null)
            return;
        const fresh = withPins(res);
        const i = fresh.findIndex(x => x.id === it.id); // follow the row to its new place
        keepIndex = i >= 0 ? i : index;
        store = L.deliver(store, gen, fresh);
    }

    function activate(index: int, mods: var): void {
        const it = items[index];
        if (!it)
            return;
        route.provider.activate(it, mods, context(store.gen));
        hide();
    }

    // dd/x: providers with remove() (clipboard) delete the row and deliver the new list.
    function remove(index: int): void {
        const it = items[index];
        if (!it || subItems || !route.provider.remove)
            return;
        keepIndex = index;
        const res = route.provider.remove(it, route.query, context(store.gen));
        if (res !== null)
            store = L.deliver(store, store.gen, res);
    }

    function wipe(): void {
        if (subItems || !route.provider.wipe)
            return;
        if (!wipeArmed) {
            wipeArmed = true;
            return;
        }
        wipeArmed = false;
        Clipboard.forgetThumbs();
        const res = route.provider.wipe(route.query, context(store.gen));
        if (res !== null)
            store = L.deliver(store, store.gen, res);
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.toggleMode("");
        }

        function open(query: string): void {
            root.show(query);
        }

        function mode(name: string): void {
            root.toggleMode(name);
        }

        function resume(): void {
            root.show(root.lastText);
        }

        function close(): void {
            root.hide();
        }
    }

    Connections {
        target: Clipboard

        function onToggleRequested(): void {
            root.toggleMode("clipboard");
        }
    }

    Connections {
        target: ShellState

        function onLauncherRequested(mode: string): void {
            root.toggleMode(mode);
        }
    }

    // Desktop entries load asynchronously and change on install: refresh apps.
    Connections {
        target: DesktopEntries.applications

        function onValuesChanged(): void {
            if (root.shown && root.route.provider.name === "apps" && !root.subItems)
                root.runQuery();
        }
    }

    Timer {
        id: debounce

        onTriggered: root.runQuery()
    }

    Component {
        id: jobComponent

        Process {
            id: job

            property string key
            property var callback: null

            stdout: StdioCollector {
                onStreamFinished: {
                    if (job.callback) {
                        delete root.jobs[job.key];
                        job.callback(text);
                    }
                    job.destroy();
                }
            }
        }
    }

    Process {
        id: bindsProc

        command: Compositor.umbriel ? ["umbriel", "config", "get", "keybinds"] : [Paths.helper("nsh-niri-binds")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const out = JSON.parse(text);
                    root.binds = Compositor.umbriel ? KeysProvider.umbrielBinds(out) : out.binds || [];
                    for (const w of out.warnings || [])
                        console.warn("neoshell launcher: niri binds:", w);
                } catch (e) {
                    console.warn("neoshell launcher: nsh-niri-binds:", e);
                }
                if (root.shown && root.route.provider.name === "keys")
                    root.search(root.query);
            }
        }
    }

    Process {
        id: composeProc

        command: [Paths.helper("nsh-compose")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const out = JSON.parse(text);
                    root.compose = out.entries || [];
                    for (const w of out.warnings || [])
                        console.warn("neoshell launcher: compose:", w);
                } catch (e) {
                    console.warn("neoshell launcher: nsh-compose:", e);
                }
                if (root.shown && root.route.provider.name === "compose")
                    root.runQuery();
            }
        }
    }

    FileView {
        id: frecencyFile

        path: Paths.stateDir + "/launcher-frecency.json"
        onLoaded: {
            try {
                root.frecency = JSON.parse(text() || "{}");
            } catch (e) {
                console.warn("neoshell launcher: frecency file unreadable, starting fresh:", e);
            }
        }
        __printErrors: false // missing until the first launch
    }

    FileView {
        path: root.unicodeWanted ? Paths.shellDir + "/data/unicode.json" : ""
        onLoaded: {
            root.unicode = JSON.parse(text());
            if (root.shown && root.route.provider.name === "unicode")
                root.runQuery();
        }
    }

    GlassLoader {
        open: root.shown

        GlassWindow {
            id: win

            module: "launcher"
            glass: panel
            shadow: Theme.shadow
            screen: root.screen
            implicitWidth: Theme.s(Config.get("launcher.width", 680)) + 2 * inset
            // Spotlight: just the search field until there is something to list.
            readonly property bool collapsed: root.spotlight && field.text === "" && !root.subItems
            implicitHeight: (collapsed ? Theme.s(38) + 2 * panel.padding : Theme.s(Config.get("launcher.height", 460))) + 2 * inset
            exclusionMode: ExclusionMode.Ignore
            anchors.top: true
            // Fixed top edge so a growing spotlight does not jump.
            margins.top: Math.round(screen ? screen.height * 0.22 : 200) - inset // qmllint disable missing-property
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            function restart(): void {
                vimNav.reset();
                field.text = root.startText;
                field.cursorPosition = field.text.length;
                if (field.text === "")
                    root.search("");
            }

            Component.onCompleted: restart()

            Connections {
                target: root

                function onRestarted(): void {
                    win.restart();
                }
            }

            VimNav {
                id: vimNav

                hasInput: true
                Component.onCompleted: reset()
                onCloseRequested: root.hide()
                onAction: (name, count) => {
                    const n = list.count;
                    if (name !== "wipe")
                        root.wipeArmed = false;
                    const step = {
                        down: count,
                        up: -count,
                        half_down: 8 * count,
                        half_up: -8 * count
                    }[name];
                    if (step !== undefined)
                        list.currentIndex = L.clamp(list.currentIndex + step, n);
                    else if (name === "first")
                        list.currentIndex = 0;
                    else if (name === "last")
                        list.currentIndex = n - 1;
                    else if (name === "activate")
                        root.activate(list.currentIndex, {
                            ctrl: false
                        });
                    else if (name === "activate_alt")
                        root.activate(list.currentIndex, {
                            ctrl: true
                        });
                    else if (name === "activate_paste" && root.route.provider.name === "clipboard")
                        root.activate(list.currentIndex, {
                            paste: true
                        });
                    else if (name === "dismiss")
                        root.remove(list.currentIndex);
                    else if (name === "pin")
                        root.togglePin(list.currentIndex);
                    else if (name === "wipe")
                        root.wipe();
                    else if (name === "yank" && list.currentItem) {
                        const it = root.items[list.currentIndex];
                        Quickshell.clipboardText = root.route.provider.copyText ? root.route.provider.copyText(it) : it.title;
                    } else if (name === "right" && !root.subItems && root.route.provider.actions && list.currentItem) {
                        const acts = root.route.provider.actions(root.items[list.currentIndex], root.context(root.store.gen));
                        if (acts.length > 0) {
                            root.subItems = acts;
                            list.currentIndex = 0;
                        }
                    } else if (name === "left" && root.subItems) {
                        root.subItems = null;
                        list.currentIndex = 0;
                    } else if (name === "help")
                        hints.expanded = !hints.expanded;
                }
            }

            GlassPanel {
                id: panel

                anchors.fill: parent
                anchors.margins: win.inset
                padding: Theme.s(18)

                Item {
                    focus: vimNav.mode === "normal"
                    Keys.onPressed: event => vimNav.handle(event)
                }

                Column {
                    anchors.fill: parent
                    spacing: 12

                    Row {
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            id: fieldBox

                            width: parent.width - chip.width - badge.width - 20
                            height: Theme.s(38)
                            radius: height / 2
                            color: Qt.alpha(Theme.bg, 0.4)
                            border.color: field.activeFocus ? Theme.primary : Qt.alpha(Theme.fg, 0.1)

                            VimTextField {
                                id: field

                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                verticalAlignment: TextInput.AlignVCenter
                                nav: vimNav
                                focus: vimNav.mode === "insert"
                                color: Theme.fg
                                selectionColor: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize + 2
                                onTextChanged: {
                                    root.search(text);
                                    list.currentIndex = 0;
                                }
                            }

                            Text {
                                anchors.fill: field
                                verticalAlignment: Text.AlignVCenter
                                visible: field.text === ""
                                text: root.route.provider.hint + "   ·   > run  = calc  ! windows  ~ files  : unicode  + compose  ? keys  ; clipboard  @ power" + (root.spotlight ? "  & apps" : "")
                                elide: Text.ElideRight
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                            }
                        }

                        Rectangle {
                            id: chip

                            anchors.verticalCenter: parent.verticalCenter
                            width: chipText.implicitWidth + 16
                            height: 22
                            radius: 11
                            color: Qt.alpha(Theme.info, 0.22)

                            Text {
                                id: chipText

                                anchors.centerIn: parent
                                text: root.subItems ? "actions" : root.route.provider.name
                                color: Theme.info
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 2
                            }
                        }

                        ModeBadge {
                            id: badge

                            nav: vimNav
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Full panel width: the selection shades edge to edge.
                    ListView {
                        id: list

                        visible: !win.collapsed
                        x: -panel.padding
                        width: parent.width + 2 * panel.padding
                        height: parent.height - y - hints.height - 12
                        clip: true
                        model: root.items
                        onModelChanged: if (root.keepIndex >= 0) {
                            const i = root.keepIndex;
                            root.keepIndex = -1;
                            Qt.callLater(() => list.currentIndex = L.clamp(i, list.count));
                        }
                        highlightMoveDuration: Theme.dur(100)
                        // Size snaps: the default 400 px/s resize grows the
                        // first highlight from 0 like a loading bar.
                        highlightResizeDuration: 0
                        highlight: Rectangle {
                            color: Qt.alpha(Theme.primary, 0.22)
                        }

                        delegate: Item {
                            id: row

                            required property var modelData
                            required property int index

                            width: ListView.view.width
                            height: Theme.s(row.modelData.thumb ? 64 : 44)
                            // Opens a submenu with l / → (desktop actions, colour formats).
                            readonly property bool hasActions: !root.subItems && ((row.modelData.entry && row.modelData.entry.actions && row.modelData.entry.actions.length > 0) || root.route.provider.name === "colors")

                            Component.onCompleted: if (row.modelData.thumb)
                                Clipboard.requestThumb(row.modelData.thumb, row.modelData.clipId)

                            Rectangle {
                                anchors.fill: parent
                                visible: rowMouse.containsMouse && !row.ListView.isCurrentItem
                                color: Qt.alpha(Theme.primary, 0.1)
                            }

                            MouseArea {
                                id: rowMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    list.currentIndex = row.index;
                                    root.activate(row.index, {
                                        ctrl: false
                                    });
                                }
                            }

                            Text {
                                id: chevron

                                anchors.right: parent.right
                                anchors.rightMargin: panel.padding
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.hasActions
                                text: "\u{F0142}"
                                color: Qt.alpha(Theme.muted, 0.8)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize + 2
                            }

                            Text {
                                id: pinMark

                                anchors.right: chevron.visible ? chevron.left : parent.right
                                anchors.rightMargin: chevron.visible ? 8 : panel.padding
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !!row.modelData.pinned
                                text: "\u{F0403}"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                            }

                            Item {
                                id: iconBox

                                x: panel.padding
                                width: row.modelData.thumb ? 88 : 28
                                height: row.modelData.thumb ? 52 : 28
                                anchors.verticalCenter: parent.verticalCenter

                                Image {
                                    anchors.fill: parent
                                    visible: !!row.modelData.thumb
                                    source: visible ? (Clipboard.thumbs[row.modelData.thumb] ?? "") : ""
                                    sourceSize.width: 176
                                    sourceSize.height: 104
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }

                                IconImage {
                                    anchors.fill: parent
                                    visible: !row.modelData.glyph && !row.modelData.thumb && !!row.modelData.icon
                                    source: visible ? (Quickshell.iconPath(row.modelData.icon, true) || Quickshell.iconPath("application-x-executable", true)) : ""
                                    asynchronous: true
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !!row.modelData.glyph
                                    text: row.modelData.glyph ?? ""
                                    color: row.modelData.glyphColor ?? Theme.fg
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 22
                                }
                            }

                            Column {
                                anchors.left: iconBox.right
                                anchors.leftMargin: 12
                                anchors.right: pinMark.visible ? pinMark.left : chevron.visible ? chevron.left : parent.right
                                anchors.rightMargin: pinMark.visible || chevron.visible ? 8 : panel.padding
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    width: parent.width
                                    text: row.modelData.title ?? ""
                                    elide: Text.ElideRight
                                    color: row.ListView.isCurrentItem ? Theme.fg : Qt.alpha(Theme.fg, 0.85)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize + 1
                                }

                                Text {
                                    width: parent.width
                                    visible: text !== ""
                                    text: row.modelData.subtitle ?? ""
                                    elide: Text.ElideMiddle
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize - 2
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: list.count === 0 && field.text !== ""
                            text: root.store.pending ? "…" : root.route.provider.name === "clipboard" && root.route.query === "" ? "clipboard history is empty" : "no results"
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }
                    }

                    KeyHints {
                        id: hints

                        visible: !win.collapsed
                        nav: vimNav
                        width: parent.width
                        items: root.route.provider.name === "clipboard" && !root.subItems ? [
                            {
                                action: "down",
                                label: "down"
                            },
                            {
                                action: "up",
                                label: "up"
                            },
                            {
                                action: "activate",
                                label: "copy"
                            },
                            {
                                action: "activate_paste",
                                label: "copy + paste"
                            },
                            {
                                action: "dismiss",
                                label: "delete"
                            },
                            {
                                action: "wipe",
                                label: root.wipeArmed ? "AGAIN to wipe all history" : "wipe all"
                            },
                            {
                                action: "normal",
                                label: "normal"
                            },
                            {
                                action: "close",
                                label: "close"
                            }
                        ] : [
                            {
                                action: "down",
                                label: "down"
                            },
                            {
                                action: "up",
                                label: "up"
                            },
                            {
                                action: "activate",
                                label: "open"
                            },
                            {
                                action: "activate_alt",
                                label: "in terminal"
                            },
                            {
                                action: root.subItems ? "left" : "right",
                                label: root.subItems ? "back" : "actions"
                            },
                            {
                                action: "yank",
                                label: "copy"
                            },
                            {
                                action: "pin",
                                label: list.currentItem && root.items[list.currentIndex] && root.items[list.currentIndex].pinned ? "unpin" : "pin"
                            },
                            {
                                action: "normal",
                                label: "normal"
                            },
                            {
                                action: "close",
                                label: "close"
                            },
                            {
                                action: "help",
                                label: "keys"
                            }
                        ]
                    }
                }
            }
        }
    }
}
