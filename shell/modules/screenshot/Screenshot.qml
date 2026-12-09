pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components
import "screenshot.js" as S
import "../../components/freeze.js" as F

// Screenshots over the shared frozen frame (components/FreezeOverlay), after
// Omarchy's Omasnap. nsh screenshot region | window | output | all | ocr | qr
// | scroll. In the overlay (smart mode): hover lights the window under the
// pointer; click = that window, click outside windows = that output, drag =
// region (captured on release). m / M cycle smart → window → output → all;
// Tab / Shift+Tab lock the region shape (free, 1:1, 3:4, 16:9) even mid-drag;
// s toggles a scrolling capture for the next region; p / P cycle what the shot
// is for: save → OCR (text to the clipboard) → QR (decoded); e toggles "edit after"
// (satty); r restores the last region; Ctrl+a selects the output; v anchors /
// hjkl moves (HJKL 1 px) / o swaps corners / Enter captures from the
// keyboard; Space shows recent shots on the right (click one to edit it);
// ? lists keys; Esc cancels. Shots go to [screenshot] dir, the clipboard and
// a notification (Edit / Open).
Scope {
    id: root

    // What a capture is for: "save" | "ocr" | "qr".
    property string purpose: "save"
    property string mode: "smart"
    property int aspect: 0
    property bool scrollNext: false
    property bool editAfter: false
    // Editor/viewer commands for the helper (edit, and the notification's Edit/Open).
    readonly property var shotEnv: ["env", "NSH_SHOT_EDITOR=" + Config.get("screenshot.editor", "satty"), "NSH_SHOT_VIEWER=" + Config.get("screenshot.viewer", "xdg-open")]
    property bool help: false
    property var sel: S.create(0, 0)
    property var pressAt: null
    property var rects: []
    property var pending: []
    property var scrollRect: null
    readonly property real ratio: S.ASPECTS[aspect].ratio
    readonly property string dir: Config.get("screenshot.dir", "~/Pictures/Screenshots")
    readonly property var recent: ShellState.get("screenshotRecent", [])
    readonly property bool shelf: ShellState.get("screenshotShelf", true) !== false
    readonly property int topInset: Config.get("modules.bar.enabled", true) && !ShellState.get("barHidden", false) ? Config.get("bar.height", 40) : 0
    // What a click / Enter would capture now: {kind, rect, id?}.
    readonly property var target: {
        const p = sel.cursor;
        const r = S.rect(sel, ratio);
        if (r)
            return {
                kind: "region",
                rect: r
            };
        if (mode === "all")
            return {
                kind: "all",
                rect: overlay.bounds
            };
        if (mode === "smart" || mode === "window") {
            const w = S.windowAt(rects, p);
            if (w)
                return {
                    kind: "window",
                    rect: w,
                    id: w.id
                };
            if (mode === "window")
                return null;
        }
        const o = F.outputAt(overlay.outputs, p);
        return o ? {
            kind: "output",
            rect: o,
            name: o.name
        } : null;
    }

    function open(why: string, startMode: string): void {
        if (overlay.active || job.running || hideDelay.running || scrollProc.running)
            return;
        purpose = why;
        mode = startMode || Config.get("screenshot.mode", "smart");
        aspect = 0;
        scrollNext = startMode === "scroll";
        if (scrollNext)
            mode = "smart";
        help = false;
        editAfter = Config.get("screenshot.editAfter", false);
        const scr = Compositor.focusedScreen();
        if (!scr)
            return;
        rects = Compositor.umbriel ? S.umbrielRects(Compositor.windows, overlay.outputs) : [];
        layoutProc.running = !Compositor.umbriel;
        overlay.keyScreen = scr;
        update(S.create(scr.x + scr.width / 2, scr.y + scr.height / 2));
        overlay.active = true;
    }

    function update(s: var): void {
        sel = s;
        overlay.cursorX = s.cursor.x;
        overlay.cursorY = s.cursor.y;
    }

    // Hide the overlay first so grim sees the screen, not the frozen frame.
    function capture(t: var): void {
        if (!t)
            return;
        if (t.kind === "region")
            ShellState.set("screenshotLastRegion", t.rect);
        if (scrollNext && t.kind === "region" && purpose === "save") {
            overlay.active = false;
            startScroll(t.rect);
            return;
        }
        overlay.active = false;
        if (purpose !== "save")
            run([purpose, S.geometry(t.rect)], true);
        else
        // shortcut: umbriel window shots fall through to a region grab (overlapping windows show); grim -T <toplevel> could capture the window alone
        if (t.kind === "window" && !Compositor.umbriel)
            run(["window", String(t.id)], true);
        else if (t.kind === "output")
            run(["output", t.name], true);
        else if (t.kind === "all")
            run(["all"], true);
        else
            run(["region", S.geometry(t.rect)], true);
    }

    function run(args: var, afterHide: bool): void {
        pending = args;
        if (afterHide)
            hideDelay.restart();
        else
            hideDelay.triggered();
    }

    function remember(path: string): void {
        ShellState.set("screenshotRecent", [path].concat(recent.filter(p => p !== path)).slice(0, Config.get("screenshot.recent", 6)));
        if (editAfter)
            Quickshell.execDetached(root.shotEnv.concat([Paths.helper("nsh-screenshot"), "edit", path]));
    }

    function startScroll(r: var): void {
        scrollRect = r;
        scrollOut.running = true;
    }

    function finishScroll(ok: bool): void {
        if (scrollProc.running)
            scrollProc.write(ok ? "done\n" : "cancel\n");
        scrollRect = null;
    }

    function key(event: var): void {
        const cmd = S.regionKey(event.key, event.text, (event.modifiers & Qt.ControlModifier) !== 0);
        if (cmd === "anchor")
            update(S.anchor(sel));
        else if (cmd === "swap")
            update(S.swap(sel));
        else if (cmd === "whole")
            update(S.whole(sel, F.outputAt(overlay.outputs, sel.cursor)));
        else if (cmd === "aspect" || cmd === "aspect_prev")
            aspect = (aspect + (cmd === "aspect" ? 1 : S.ASPECTS.length - 1)) % S.ASPECTS.length;
        else if (cmd === "mode" || cmd === "mode_prev")
            mode = S.nextMode(mode, cmd === "mode" ? 1 : -1);
        else if (cmd === "scroll")
            scrollNext = !scrollNext;
        else if (cmd === "parse" || cmd === "parse_prev")
            purpose = S.nextPurpose(purpose, cmd === "parse" ? 1 : -1);
        else if (cmd === "edit")
            editAfter = !editAfter;
        else if (cmd === "help")
            help = !help;
        else if (cmd === "shelf")
            ShellState.set("screenshotShelf", shelf ? false : null);
        else if (cmd === "restore") {
            const r = ShellState.get("screenshotLastRegion", null);
            if (r)
                update(S.whole(sel, r));
        } else if (cmd === "capture")
            capture(target);
    }

    IpcHandler {
        target: "screenshot"

        function region(): void {
            root.open("save", "");
        }
        function ocr(): void {
            root.open("ocr", "");
        }
        function qr(): void {
            root.open("qr", "");
        }
        function scroll(): void {
            root.open("save", "scroll");
        }
        // The focused window (niri's screenshot-window).
        function window(): void {
            const w = Compositor.focusedWindow;
            if (w)
                root.run(["window", String(w.id)], false);
            else
                console.warn("neoshell screenshot: no focused window");
        }
        // The focused output.
        function output(): void {
            if (Compositor.focusedOutput)
                root.run(["output", Compositor.focusedOutput], false);
        }
        function all(): void {
            root.run(["all"], false);
        }
    }

    // niri window layout at open (its event stream carries no geometry).
    Process {
        id: layoutProc

        command: ["sh", "-c", "niri msg -j windows; niri msg -j workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                try {
                    root.rects = S.windowRects(JSON.parse(lines[0]), JSON.parse(lines[1]), overlay.outputs, root.topInset);
                } catch (e) {
                    console.warn("neoshell screenshot: window layout:", e);
                }
            }
        }
    }

    // Lets niri drop the overlay surfaces before grim reads the screen.
    Timer {
        id: hideDelay

        interval: 150
        onTriggered: {
            if (job.running)
                return;
            job.command = root.shotEnv.concat(["NSH_SHOT_DIR=" + root.dir, "NSH_SHOT_NOTIFY=" + (Config.get("screenshot.notify", true) && root.purpose === "save" ? "1" : "0"), Paths.helper("nsh-screenshot")]).concat(root.pending);
            job.running = true;
        }
    }

    Process {
        id: job

        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                if (!out)
                    return;
                console.info("neoshell screenshot:", root.pending[0], "→", out.split("\n")[0]);
                if (["region", "window", "output", "all"].indexOf(root.pending[0]) >= 0)
                    root.remember(out);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    console.warn("neoshell screenshot:", text.trim());
            }
        }
    }

    // Scrolling capture: a file name, then nsh-scrollshot until Done/Cancel.
    Process {
        id: scrollOut

        command: ["env", "NSH_SHOT_DIR=" + root.dir, Paths.helper("nsh-screenshot"), "newpath"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (!path || !root.scrollRect)
                    return;
                scrollProc.command = [Paths.helper("nsh-scrollshot"), S.geometry(root.scrollRect), path];
                scrollProc.running = true;
            }
        }
    }

    Process {
        id: scrollProc

        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.scrollRect = null;
                try {
                    const r = JSON.parse(text);
                    if (r.ok) {
                        Quickshell.execDetached(root.shotEnv.concat(["NSH_SHOT_NOTIFY=" + (Config.get("screenshot.notify", true) ? "1" : "0"), Paths.helper("nsh-screenshot"), "saved", r.path]));
                        root.remember(r.path);
                    } else if (r.error !== "cancelled") {
                        console.warn("neoshell screenshot: scroll:", r.error);
                    }
                } catch (e) {
                    console.warn("neoshell screenshot: scroll:", text);
                }
            }
        }
    }

    // The live region outline (click-through) and its Done/Cancel bar while
    // a scrolling capture runs.
    Variants {
        model: root.scrollRect ? Quickshell.screens.filter(s => {
            const r = root.scrollRect;
            return r.x < s.x + s.width && r.x + r.width > s.x && r.y < s.y + s.height && r.y + r.height > s.y;
        }) : []

        PanelWindow {
            id: outline

            required property ShellScreen modelData

            screen: modelData
            color: "transparent"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "neoshell:screenshot-scroll"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Rectangle {
                x: root.scrollRect ? root.scrollRect.x - outline.modelData.x - 3 : 0
                y: root.scrollRect ? root.scrollRect.y - outline.modelData.y - 3 : 0
                width: root.scrollRect ? root.scrollRect.width + 6 : 0
                height: root.scrollRect ? root.scrollRect.height + 6 : 0
                color: "transparent"
                border.width: 2
                border.color: Theme.primary
                radius: 4
            }
        }
    }

    LazyLoader {
        active: root.scrollRect !== null

        PanelWindow {
            id: bar

            readonly property var r: root.scrollRect
            readonly property ShellScreen scr: Quickshell.screens.find(s => r && r.x + r.width / 2 >= s.x && r.x + r.width / 2 < s.x + s.width) ?? Quickshell.screens[0]

            screen: scr
            color: "transparent"
            anchors.top: true
            anchors.left: true
            implicitWidth: controls.implicitWidth + 24
            implicitHeight: controls.implicitHeight + 16
            // Under the region when there is room, else inside its bottom edge.
            margins.left: r ? Math.max(8, Math.min(scr.width - implicitWidth - 8, r.x - scr.x + r.width / 2 - implicitWidth / 2)) : 0 // qmllint disable missing-property
            margins.top: r ? (r.y - scr.y + r.height + 12 + implicitHeight < scr.height ? r.y - scr.y + r.height + 12 : r.y - scr.y + r.height - implicitHeight - 12) : 0 // qmllint disable missing-property
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "neoshell:screenshot-scroll"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Qt.alpha(Theme.bg, 0.9)
                border.color: Qt.alpha(Theme.fg, 0.15)

                Item {
                    focus: true
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            root.finishScroll(true);
                        else if (event.key === Qt.Key_Escape)
                            root.finishScroll(false);
                    }
                }

                Row {
                    id: controls

                    anchors.centerIn: parent
                    spacing: 14

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F04E3}  Scroll the page, then"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }

                    Repeater {
                        model: [["Done ⏎", true], ["Cancel Esc", false]]

                        Rectangle {
                            id: btn

                            required property var modelData

                            width: label.implicitWidth + 20
                            height: label.implicitHeight + 10
                            radius: height / 2
                            color: btnMouse.containsMouse ? Qt.alpha(Theme.primary, 0.35) : Qt.alpha(Theme.fg, 0.08)

                            Text {
                                id: label

                                anchors.centerIn: parent
                                text: btn.modelData[0]
                                color: btn.modelData[1] ? Theme.primary : Theme.fg
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.bold: btn.modelData[1]
                            }

                            MouseArea {
                                id: btnMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.finishScroll(btn.modelData[1])
                            }
                        }
                    }
                }
            }
        }
    }

    FreezeOverlay {
        id: overlay

        module: "screenshot"
        plainStep: 20
        shiftStep: 1
        decoration: decorationComponent
        onHovered: (x, y) => root.update(S.hover(root.sel, x, y, overlay.bounds))
        onNudged: (dx, dy) => root.update(S.nudge(root.sel, dx, dy, overlay.bounds))
        onPressed: (x, y) => {
            root.pressAt = {
                x: x,
                y: y
            };
            if (root.mode === "smart")
                root.update(S.press(root.sel, x, y, overlay.bounds));
        }
        onReleased: (x, y) => {
            const drag = S.isDrag(root.pressAt, {
                x: x,
                y: y
            });
            root.pressAt = null;
            if (root.mode === "smart" && drag) {
                const s = S.release(root.sel, x, y, overlay.bounds);
                root.update(s);
                root.capture(root.target);
                return;
            }
            // A click: forget the press anchor, capture what is under it.
            root.update(S.hover(S.create(x, y), x, y, overlay.bounds));
            root.capture(root.target);
        }
        onCancelled: overlay.active = false
        onKey: event => root.key(event)
    }

    Component {
        id: decorationComponent

        Item {
            id: deco

            property var frame: null
            readonly property real ox: frame ? frame.x : 0
            readonly property real oy: frame ? frame.y : 0
            readonly property bool keyHere: frame !== null && frame.screen === overlay.keyScreen
            readonly property var r: root.target ? root.target.rect : null
            // highlight in local coords, clamped to this output
            readonly property real sTop: r ? Math.max(0, Math.min(height, r.y - oy)) : height
            readonly property real sBottom: r ? Math.max(0, Math.min(height, r.y + r.height - oy)) : height
            readonly property real sLeft: r ? Math.max(0, Math.min(width, r.x - ox)) : 0
            readonly property real sRight: r ? Math.max(0, Math.min(width, r.x + r.width - ox)) : 0
            readonly property real cx: overlay.cursorX - ox
            readonly property real cy: overlay.cursorY - oy
            readonly property color dim: Qt.alpha("black", 0.45)
            readonly property bool freeCursor: root.sel.phase === "idle" && (root.mode === "smart")

            Rectangle {
                width: parent.width
                height: deco.sTop
                color: deco.dim
            }

            Rectangle {
                y: deco.sBottom
                width: parent.width
                height: parent.height - deco.sBottom
                color: deco.dim
            }

            Rectangle {
                y: deco.sTop
                width: deco.sLeft
                height: deco.sBottom - deco.sTop
                color: deco.dim
            }

            Rectangle {
                x: deco.sRight
                y: deco.sTop
                width: parent.width - deco.sRight
                height: deco.sBottom - deco.sTop
                color: deco.dim
            }

            Rectangle {
                visible: deco.r !== null && deco.sRight > deco.sLeft
                x: deco.sLeft - 2
                y: deco.sTop - 2
                width: deco.sRight - deco.sLeft + 4
                height: deco.sBottom - deco.sTop + 4
                color: "transparent"
                border.color: root.scrollNext ? Theme.warn : Theme.primary
                border.width: root.target && root.target.kind === "region" ? 1 : 3
                radius: root.target && root.target.kind === "window" ? 12 : 0
            }

            // crosshair while nothing is anchored
            Rectangle {
                visible: deco.freeCursor
                x: deco.cx
                width: 1
                height: parent.height
                color: Qt.alpha(Theme.primary, 0.35)
            }

            Rectangle {
                visible: deco.freeCursor
                y: deco.cy
                width: parent.width
                height: 1
                color: Qt.alpha(Theme.primary, 0.35)
            }

            // size of the selection / target at the pointer
            Rectangle {
                visible: deco.r !== null && deco.sRight > deco.sLeft && deco.cx >= 0 && deco.cx < parent.width && deco.cy >= 0 && deco.cy < parent.height
                x: Math.min(deco.cx + 16, parent.width - width - 4)
                y: Math.min(deco.cy + 20, parent.height - height - 4)
                width: sizeText.implicitWidth + 14
                height: sizeText.implicitHeight + 8
                radius: height / 2
                color: Qt.alpha(Theme.bg, 0.85)

                Text {
                    id: sizeText

                    anchors.centerIn: parent
                    readonly property real dpr: deco.frame ? deco.frame.screen.devicePixelRatio : 1 // qmllint disable missing-property
                    text: deco.r ? Math.round(deco.r.width * dpr) + " × " + Math.round(deco.r.height * dpr) + (root.ratio > 0 ? "  " + S.ASPECTS[root.aspect].label : "") : ""
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            // status pill
            Rectangle {
                visible: deco.keyHere
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 28
                width: status.implicitWidth + 28
                height: status.implicitHeight + 14
                radius: height / 2
                color: Qt.alpha(Theme.bg, 0.88)
                border.color: Qt.alpha(Theme.fg, 0.12)

                Row {
                    id: status

                    anchors.centerIn: parent
                    spacing: 14

                    Repeater {
                        model: [["Parse " + (root.purpose === "save" ? "off" : root.purpose.toUpperCase()), root.purpose === "save" ? Theme.muted : Theme.info], [root.mode === "smart" ? "Smart: click window/screen · drag region" : root.mode === "window" ? "Window" : root.mode === "output" ? "Screen" : "All screens", Theme.fg], ["Shape " + S.ASPECTS[root.aspect].label, root.ratio > 0 ? Theme.primary : Theme.muted], ["Scroll " + (root.scrollNext ? "on" : "off"), root.scrollNext ? Theme.warn : Theme.muted], ["Edit " + (root.editAfter ? "on" : "off"), root.editAfter ? Theme.primary : Theme.muted], ["? keys", Theme.muted]].filter(m => m[0] !== "")

                        Text {
                            required property var modelData

                            text: modelData[0]
                            color: modelData[1]
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 1
                        }
                    }
                }
            }

            // shortcuts card
            Rectangle {
                visible: deco.keyHere && root.help
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 28
                width: keys.implicitWidth + 32
                height: keys.implicitHeight + 24
                radius: 14
                color: Qt.alpha(Theme.bg, 0.9)

                Grid {
                    id: keys

                    anchors.centerIn: parent
                    columns: 2
                    columnSpacing: 18
                    rowSpacing: 4

                    Repeater {
                        model: ["Click", "window (screen outside windows)", "Drag", "region", "m / M", "mode: smart, window, screen, all", "Tab / ⇧Tab", "shape: free, 1:1, 3:4, 16:9", "s", "scrolling capture (then draw a region)", "p / P", "parse: off, OCR text, QR code", "e", "open the shot in the editor", "r", "restore last region", "Ctrl+a", "whole screen", "v · hjkl · o", "anchor · move · swap corner", "Enter", "capture", "Space", "recent shots", "Esc", "cancel"]

                        Text {
                            required property string modelData
                            required property int index

                            text: modelData
                            color: index % 2 === 0 ? Theme.primary : Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 1
                            font.bold: index % 2 === 0
                        }
                    }
                }
            }

            // recent shots shelf
            Column {
                visible: deco.keyHere && root.shelf && root.recent.length > 0 && root.purpose === "save"
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Text {
                    anchors.right: parent.right
                    text: "RECENT"
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 3
                    font.bold: true
                }

                Repeater {
                    model: root.recent

                    Rectangle {
                        id: thumb

                        required property string modelData
                        required property int index

                        width: 220
                        height: Math.max(60, Math.min(160, img.implicitWidth > 0 ? 220 * img.implicitHeight / img.implicitWidth : 124))
                        radius: 10
                        color: Qt.alpha(Theme.bg, 0.8)
                        border.width: thumbMouse.containsMouse ? 2 : 1
                        border.color: thumbMouse.containsMouse ? Theme.primary : Qt.alpha(Theme.fg, 0.2)
                        rotation: thumbMouse.containsMouse ? 0 : (thumb.index % 2 === 0 ? -2 : 2)
                        scale: thumbMouse.containsMouse ? 1.06 : 1

                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.dur(120)
                            }
                        }

                        Image {
                            id: img

                            anchors.fill: parent
                            anchors.margins: 4
                            source: "file://" + thumb.modelData
                            sourceSize.width: 440
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        MouseArea {
                            id: thumbMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                overlay.active = false;
                                Quickshell.execDetached(root.shotEnv.concat([Paths.helper("nsh-screenshot"), "edit", thumb.modelData]));
                            }
                        }
                    }
                }
            }
        }
    }
}
