pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services
import qs.components
import "colorpicker.js" as C

// Colour picker over the shared frozen frame (components/FreezeOverlay). A loupe
// (11×11 device px at 12×) follows the mouse; hjkl nudge 1 device px, HJKL 10; Tab
// cycles hex → rgb → hsl; Enter/click copies (wl-copy) and records the hex in a
// 20-entry history in state; Esc cancels.
// nsh colorpicker pick <hex|rgb|hsl> | history (opens the launcher's `#` list)
Scope {
    id: root

    readonly property int historySize: 20
    property string fmt: "hex"
    // {r, g, b} under the cursor, sampled from the frozen frame; null until known
    property var current: null
    // output name -> real scale (frame device px / logical px). Not
    // ShellScreen.devicePixelRatio: that is the integer wl_output scale (2 at 1.5).
    property var scales: ({})

    function pick(f: string): void {
        if (overlay.active)
            return;
        fmt = C.normFormat(f);
        current = null;
        const scr = Compositor.focusedScreen();
        if (!scr)
            return;
        overlay.keyScreen = scr;
        overlay.cursorX = scr.x + Math.floor(scr.width / 2);
        overlay.cursorY = scr.y + Math.floor(scr.height / 2);
        overlay.active = true;
    }

    function moveTo(x: real, y: real): void {
        const b = overlay.bounds;
        if (!b)
            return;
        overlay.cursorX = Math.min(Math.max(x, b.x), b.x + b.width - 0.01);
        overlay.cursorY = Math.min(Math.max(y, b.y), b.y + b.height - 0.01);
    }

    // Nudges step whole device pixels (on a 1.5-scaled output 1 logical px would
    // skip every third one), landing on the pixel's centre.
    function nudge(dx: real, dy: real): void {
        const cx = overlay.cursorX, cy = overlay.cursorY;
        let o = {
            x: 0,
            y: 0,
            k: 1
        };
        for (const s of Quickshell.screens)
            if (cx >= s.x && cx < s.x + s.width && cy >= s.y && cy < s.y + s.height)
                o = {
                    x: s.x,
                    y: s.y,
                    k: scales[s.name] || 1
                };
        moveTo(o.x + (Math.floor((cx - o.x) * o.k) + dx + 0.5) / o.k, o.y + (Math.floor((cy - o.y) * o.k) + dy + 0.5) / o.k);
    }

    function commit(): void {
        if (!current)
            return;
        const text = C.format(current, fmt);
        overlay.active = false;
        Quickshell.execDetached(["wl-copy", "--", text]);
        ShellState.set("colorHistory", C.pushHistory(ShellState.get("colorHistory", []), current, historySize));
        // shortcut: log only until notifications land (M11: notify with the swatch).
        console.info("neoshell colorpicker:", text);
    }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", Paths.cacheDir])

    IpcHandler {
        target: "colorpicker"

        // Opens the picker; the pick is copied as hex, rgb or hsl (Tab changes it).
        function pick(format: string): void {
            root.pick(format);
        }

        // Opens the history in the launcher (`#`); also returns it, newest first.
        function history(): string {
            ShellState.launcherRequested("colors");
            return ShellState.get("colorHistory", []).join("\n");
        }
    }

    FreezeOverlay {
        id: overlay

        module: "colorpicker"
        plainStep: 1
        shiftStep: 10
        decoration: loupeComponent
        onHovered: (x, y) => root.moveTo(x, y)
        onNudged: (dx, dy) => root.nudge(dx, dy)
        onReleased: (x, y) => {
            root.moveTo(x, y);
            Qt.callLater(root.commit);
        }
        onCancelled: overlay.active = false
        onKey: event => {
            if (event.key === Qt.Key_Tab)
                root.fmt = C.nextFormat(root.fmt);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                root.commit();
        }
    }

    Component {
        id: loupeComponent

        Item {
            id: deco

            property var frame: null
            readonly property real lx: overlay.cursorX - (frame ? frame.x : 0)
            readonly property real ly: overlay.cursorY - (frame ? frame.y : 0)
            readonly property bool here: frame !== null && lx >= 0 && lx < width && ly >= 0 && ly < height
            readonly property size dev: frame ? frame.view.sourceSize : Qt.size(1, 1)
            readonly property real dpr: width > 0 ? dev.width / width : 1
            readonly property var px: C.devicePixel(lx, ly, dpr, dev.width, dev.height)
            readonly property int cells: 11
            readonly property int zoom: 12
            property string file: ""

            function sample(): void {
                if (!here || file === "" || !sampler.isImageLoaded(file))
                    return;
                const ctx = sampler.getContext("2d");
                ctx.clearRect(0, 0, 1, 1);
                ctx.drawImage(file, px.x, px.y, 1, 1, 0, 0, 1, 1);
                const d = ctx.getImageData(0, 0, 1, 1).data;
                root.current = {
                    r: d[0],
                    g: d[1],
                    b: d[2]
                };
            }

            onPxChanged: sample()
            onHereChanged: sample()
            // Grab the frame once at device resolution; the sampler reads it back.
            onFrameChanged: {
                if (!frame)
                    return;
                const name = frame.screen.name;
                root.scales[name] = frame.view.sourceSize.width / frame.screen.width;
                frame.view.grabToImage(res => {
                    const path = Paths.cacheDir + "/colorpicker-" + name + ".png";
                    if (!res.saveToFile(path)) {
                        console.warn("neoshell colorpicker: cannot write", path);
                        return;
                    }
                    deco.file = "file://" + path + "?" + Date.now();
                    sampler.loadImage(deco.file);
                });
            }

            Canvas {
                id: sampler

                width: 1
                height: 1
                opacity: 0
                renderStrategy: Canvas.Immediate
                onImageLoaded: deco.sample()
            }

            // loupe + swatch, beside the cursor (flips at the edges)
            Item {
                id: box

                visible: deco.here
                width: deco.cells * deco.zoom + 2
                height: width + info.height + 6
                x: deco.lx + 24 + width > deco.width ? deco.lx - 24 - width : deco.lx + 24
                y: deco.ly + 24 + height > deco.height ? deco.ly - 24 - height : deco.ly + 24

                // Round loupe: the zoomed pixels masked to a circle.
                Item {
                    id: lens

                    width: parent.width
                    height: width

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "black"
                    }

                    ShaderEffectSource {
                        id: zoomed

                        anchors.fill: parent
                        visible: false
                        sourceItem: deco.frame ? deco.frame.view : null
                        sourceRect: Qt.rect((deco.px.x - 5) / deco.dpr, (deco.px.y - 5) / deco.dpr, deco.cells / deco.dpr, deco.cells / deco.dpr)
                        textureSize: Qt.size(deco.cells, deco.cells)
                        smooth: false
                    }

                    Rectangle {
                        id: lensMask

                        anchors.fill: parent
                        radius: width / 2
                        visible: false
                        layer.enabled: true
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: zoomed
                        maskEnabled: true
                        maskSource: lensMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        border.color: root.current ? Qt.rgba(root.current.r / 255, root.current.g / 255, root.current.b / 255, 1) : Theme.accent
                        border.width: 4

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -1
                            radius: width / 2
                            color: "transparent"
                            border.color: Qt.alpha(Theme.fg, 0.6)
                            border.width: 1
                        }
                    }

                    // the sampled pixel
                    Rectangle {
                        x: 5 * deco.zoom
                        y: 5 * deco.zoom
                        width: deco.zoom + 2
                        height: deco.zoom + 2
                        color: "transparent"
                        border.color: "white"
                        border.width: 1

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -2
                            color: "transparent"
                            border.color: "black"
                            border.width: 1
                        }
                    }
                }

                Rectangle {
                    id: info

                    anchors.top: lens.bottom
                    anchors.topMargin: 6
                    width: parent.width
                    height: 30
                    radius: height / 2
                    color: Qt.alpha(Theme.bg, 0.9)

                    Rectangle {
                        id: swatch

                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        width: 18
                        height: 18
                        radius: 9
                        color: root.current ? Qt.rgba(root.current.r / 255, root.current.g / 255, root.current.b / 255, 1) : "transparent"
                        border.color: Qt.alpha(Theme.fg, 0.4)
                    }

                    Text {
                        anchors.left: swatch.right
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: root.current ? C.format(root.current, root.fmt) : "…"
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 2
                    }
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
                    text: root.fmt.toUpperCase() + " · hjkl 1 px (HJKL 10) · Tab format · Enter/click copy · Esc cancel"
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }
            }
        }
    }
}
