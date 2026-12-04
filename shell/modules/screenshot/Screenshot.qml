pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services
import qs.components
import "screenshot.js" as S
import "../../components/freeze.js" as F

// Screenshots over the shared frozen frame (components/FreezeOverlay).
// nsh screenshot region | window | output | all | ocr | qr
// Region (also OCR/QR): hjkl 20 px, HJKL 1 px, v/Space anchor, o swap corner,
// Tab whole output, Enter capture (e: capture + edit in satty), Esc cancel. Mouse:
// drag, then Enter or a click to capture. window = the focused window; output =
// the focused output. Saved to [screenshot] dir and copied with wl-copy.
Scope {
    id: root

    // What a region capture is for: "save" | "ocr" | "qr".
    property string purpose: "save"
    property var sel: S.create(0, 0)
    // Selection when the current mouse press began (a click captures it).
    property var beforePress: null
    property bool editAfter: false
    property var pending: []
    readonly property string dir: Config.get("screenshot.dir", "~/Pictures/Screenshots")

    function open(why: string): void {
        if (overlay.active || job.running || hideDelay.running)
            return;
        purpose = why;
        const scr = Niri.focusedScreen();
        if (!scr)
            return;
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
    function capture(edit: bool): void {
        const r = S.rect(sel);
        if (!r)
            return;
        overlay.active = false;
        editAfter = edit && purpose === "save";
        run([purpose === "save" ? "region" : purpose, S.geometry(r)], true);
    }

    function run(args: var, afterHide: bool): void {
        pending = args;
        if (afterHide)
            hideDelay.restart();
        else
            hideDelay.triggered();
    }

    IpcHandler {
        target: "screenshot"

        function region(): void {
            root.open("save");
        }

        function ocr(): void {
            root.open("ocr");
        }

        function qr(): void {
            root.open("qr");
        }

        // The focused window (niri's screenshot-window).
        function window(): void {
            const w = Niri.focusedWindow;
            if (w)
                root.run(["window", String(w.id)], false);
            else
                console.warn("neoshell screenshot: no focused window");
        }

        // The focused output.
        function output(): void {
            if (Niri.focusedOutput)
                root.run(["output", Niri.focusedOutput], false);
        }

        function all(): void {
            root.run(["all"], false);
        }
    }

    // Lets niri drop the overlay surfaces before grim reads the screen.
    Timer {
        id: hideDelay

        interval: 150
        onTriggered: {
            if (job.running)
                return;
            job.command = ["env", "NSH_SHOT_DIR=" + root.dir, Paths.helper("nsh-screenshot")].concat(root.pending);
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
                // shortcut: log only until notifications land (M11: notify with Edit/Open/Copy path/Delete).
                console.info("neoshell screenshot:", root.pending[0], "→", out);
                if (root.editAfter)
                    Quickshell.execDetached([Paths.helper("nsh-screenshot"), "edit", out]);
                root.editAfter = false;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    console.warn("neoshell screenshot:", text.trim());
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
            root.beforePress = root.sel;
            root.update(S.press(root.sel, x, y, overlay.bounds));
        }
        onReleased: (x, y) => {
            const s = S.release(root.sel, x, y, overlay.bounds);
            if (s.phase === "idle" && root.beforePress && root.beforePress.phase === "selecting") {
                root.update(root.beforePress);
                root.capture(false);
            } else {
                root.update(s);
            }
        }
        onCancelled: overlay.active = false
        onKey: event => {
            const cmd = S.regionKey(event.key, event.text);
            if (cmd === "anchor")
                root.update(S.anchor(root.sel));
            else if (cmd === "swap")
                root.update(S.swap(root.sel));
            else if (cmd === "whole")
                root.update(S.whole(root.sel, F.outputAt(overlay.outputs, root.sel.cursor)));
            else if (cmd === "capture" || cmd === "edit")
                root.capture(cmd === "edit");
        }
    }

    Component {
        id: decorationComponent

        Item {
            id: deco

            property var frame: null
            readonly property real ox: frame ? frame.x : 0
            readonly property real oy: frame ? frame.y : 0
            readonly property var r: S.rect(root.sel)
            // selection in local coords, clamped to this output
            readonly property real sTop: r ? Math.max(0, Math.min(height, r.y - oy)) : height
            readonly property real sBottom: r ? Math.max(0, Math.min(height, r.y + r.height - oy)) : height
            readonly property real sLeft: r ? Math.max(0, Math.min(width, r.x - ox)) : 0
            readonly property real sRight: r ? Math.max(0, Math.min(width, r.x + r.width - ox)) : 0
            readonly property real cx: overlay.cursorX - ox
            readonly property real cy: overlay.cursorY - oy
            readonly property color dim: Qt.alpha("black", 0.45)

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
                visible: deco.r !== null
                x: deco.sLeft - 1
                y: deco.sTop - 1
                width: deco.sRight - deco.sLeft + 2
                height: deco.sBottom - deco.sTop + 2
                color: "transparent"
                border.color: Theme.accent
                border.width: 1
            }

            // crosshair while the cursor is free
            Rectangle {
                visible: root.sel.phase !== "selecting"
                x: deco.cx
                width: 1
                height: parent.height
                color: Qt.alpha(Theme.accent, 0.7)
            }

            Rectangle {
                visible: root.sel.phase !== "selecting"
                y: deco.cy
                width: parent.width
                height: 1
                color: Qt.alpha(Theme.accent, 0.7)
            }

            Rectangle {
                visible: deco.r !== null && deco.sRight > deco.sLeft
                x: Math.min(deco.sLeft, parent.width - width)
                y: deco.sBottom + 6 + height > parent.height ? Math.max(0, deco.sTop - height - 6) : deco.sBottom + 6
                width: sizeText.implicitWidth + 12
                height: sizeText.implicitHeight + 6
                radius: 4
                color: Qt.alpha(Theme.bg, 0.85)

                Text {
                    id: sizeText

                    anchors.centerIn: parent
                    text: deco.r ? deco.r.width + "×" + deco.r.height : ""
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            Rectangle {
                visible: deco.frame !== null && deco.frame.screen === overlay.keyScreen
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 24
                width: hints.implicitWidth + 24
                height: hints.implicitHeight + 12
                radius: 8
                color: Qt.alpha(Theme.bg, 0.85)

                Text {
                    id: hints

                    anchors.centerIn: parent
                    text: (root.purpose === "save" ? "" : root.purpose.toUpperCase() + " · ") + "hjkl move (HJKL 1 px) · v anchor · o corner · Tab output · Enter capture" + (root.purpose === "save" ? " · e edit" : "") + " · Esc cancel"
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }
            }
        }
    }
}
