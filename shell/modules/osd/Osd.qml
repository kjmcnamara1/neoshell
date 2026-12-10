pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services

// Volume / mic / brightness / Caps Lock / keyboard shortcuts / monitor-profile
// on-screen display, bottom centre of the focused output. It reacts to service
// change signals, so changes made by any program (wpctl, pavucontrol, ...)
// show it too.
// nsh osd show <volume|mic|brightness> <0..1>
Scope {
    id: root

    property string kind: "volume" // "volume" | "mic" | "brightness" | "capslock" | "shortcuts" | "profile"
    // Icon-only kinds (capslock, shortcuts): a circle, no bar or percentage.
    readonly property bool iconOnly: kind === "capslock" || kind === "shortcuts"
    readonly property string glyphFont: kind === "capslock" ? CapsLock.iconFont : Theme.fontFamily
    readonly property int glyphSize: kind === "capslock" && CapsLock.glyph === "" ? 24 : 20 // Material Symbols' 24 px grid
    property string label: "" // profile: the monitor profile just applied
    property real value: 0 // 0..1 (volume may exceed 1)
    property bool muted: false
    property string output: "" // brightness: the one screen it shows on; "" = every screen
    property bool shown: false // fades out when false
    property bool mapped: false // window exists; stays true through the fade

    // Last seen {volume, muted} per node; null means "not read yet", so the
    // first value after startup or a default-device switch never shows the OSD.
    property var sinkLast: null
    property var sourceLast: null

    function show(kind: string, value: real, muted: bool): void {
        showOn(kind, value, muted, "");
    }

    function showOn(kind: string, value: real, muted: bool, output: string): void {
        root.output = output;
        root.kind = kind;
        root.value = value;
        root.muted = muted;
        shown = true;
        mapped = true;
        hideTimer.restart();
    }

    function snapshot(node: PwNode): var {
        return node?.ready && node.audio ? {
            volume: node.audio.volume,
            muted: node.audio.muted
        } : null;
    }

    function differs(a: var, b: var): bool {
        return a !== null && b !== null && (a.volume !== b.volume || a.muted !== b.muted);
    }

    function sinkUpdated(): void {
        const now = snapshot(Audio.sink);
        if (differs(sinkLast, now))
            show("volume", now.volume, now.muted);
        sinkLast = now;
    }

    function sourceUpdated(): void {
        const now = snapshot(Audio.source);
        if (sourceLast !== null && now !== null && sourceLast.muted !== now.muted)
            show("mic", now.volume, now.muted);
        sourceLast = now;
    }

    function glyph(): string {
        if (kind === "capslock")
            return CapsLock.icon;
        if (kind === "shortcuts")
            return String.fromCodePoint(0xF030C); // keyboard
        if (kind === "brightness")
            return String.fromCodePoint(0xF00E0); // nf-md-brightness_7
        if (kind === "profile")
            return String.fromCodePoint(0xF0379); // nf-md-monitor_multiple
        if (kind === "mic")
            return String.fromCodePoint(muted ? 0xF036D : 0xF036C); // microphone(_off)
        if (muted || value <= 0)
            return String.fromCodePoint(0xF0581); // volume_off
        return String.fromCodePoint(value < 0.34 ? 0xF057F : value < 0.67 ? 0xF0580 : 0xF057E);
    }

    Connections {
        target: Audio

        function onSinkChanged() {
            root.sinkLast = root.snapshot(Audio.sink);
        }
        function onSourceChanged() {
            root.sourceLast = root.snapshot(Audio.source);
        }
    }

    Connections {
        target: Audio.sink

        function onReadyChanged() {
            root.sinkLast = root.snapshot(Audio.sink);
        }
    }

    Connections {
        target: Audio.sink?.audio ?? null

        function onVolumesChanged() {
            root.sinkUpdated();
        }
        function onMutedChanged() {
            root.sinkUpdated();
        }
    }

    Connections {
        target: Audio.source

        function onReadyChanged() {
            root.sourceLast = root.snapshot(Audio.source);
        }
    }

    Connections {
        target: Audio.source?.audio ?? null

        function onMutedChanged() {
            root.sourceUpdated();
        }
    }

    Connections {
        target: Brightness

        function onChanged(output: string, percent: real) {
            root.showOn("brightness", percent, false, output);
        }
    }

    Connections {
        target: Outputs

        function onApplied(name: string) {
            root.label = name;
            root.show("profile", 1, false);
        }
    }

    Connections {
        target: CapsLock

        function onToggled(on: bool) {
            root.show("capslock", on ? 1 : 0, !on);
        }
    }

    Connections {
        target: Compositor

        function onShortcutsToggled(on: bool) {
            root.show("shortcuts", on ? 1 : 0, !on);
        }
    }

    Timer {
        id: hideTimer

        interval: Config.get("osd.timeout", 1200)
        onTriggered: {
            root.shown = false;
            unmapTimer.restart();
        }
    }

    Timer {
        id: unmapTimer

        interval: Theme.dur(200)
        onTriggered: if (!root.shown)
            root.mapped = false
    }

    IpcHandler {
        target: "osd"

        function show(kind: string, value: real): void {
            if (["volume", "mic", "brightness"].indexOf(kind) < 0) {
                console.warn("osd: unknown kind", kind);
                return;
            }
            root.show(kind, value, false);
        }
    }

    Variants {
        model: Config.get("osd.allMonitors", true) ? Quickshell.screens : [Compositor.focusedScreen()]

        GlassWindow {
            id: win

            required property ShellScreen modelData

            module: "osd"
            glass: pill
            visible: root.mapped && (root.output === "" || root.output === modelData.name)
            screen: modelData
            anchors.bottom: true
            // The linter cannot resolve Quickshell's Margins value type across modules.
            margins.bottom: 96 // qmllint disable missing-property
            implicitWidth: pill.width
            implicitHeight: pill.height
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {} // click-through

            GlassPanel {
                id: pill

                width: root.iconOnly ? height : row.implicitWidth + 2 * 18
                height: 44
                radius: height / 2
                opacity: root.shown ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.dur(200)
                    }
                }

                Row {
                    id: row

                    anchors.centerIn: parent
                    // Centre icon-only glyphs on their ink, not their advance
                    // box: side bearings are asymmetric (the keyboard icon's
                    // ink is wider than its advance and starts at its left).
                    anchors.horizontalCenterOffset: root.iconOnly ? glyphMetrics.advanceWidth / 2 - glyphMetrics.boundingRect.x - glyphMetrics.boundingRect.width / 2 : 0
                    anchors.verticalCenterOffset: root.iconOnly ? glyph.height / 2 - (glyphFontMetrics.ascent + glyphMetrics.boundingRect.y + glyphMetrics.boundingRect.height / 2) : 0
                    spacing: 12

                    Text {
                        id: glyph

                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(22, implicitWidth)
                        horizontalAlignment: Text.AlignHCenter
                        text: root.glyph()
                        color: root.muted ? Theme.muted : Theme.fg
                        font.family: root.glyphFont
                        font.pixelSize: root.glyphSize
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.kind === "profile"
                        text: root.label
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }

                    Rectangle {
                        visible: !root.iconOnly && root.kind !== "profile"
                        anchors.verticalCenter: parent.verticalCenter
                        width: 180
                        height: 6
                        radius: 3
                        color: Qt.alpha(Theme.fg, 0.15)

                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, root.value))
                            height: parent.height
                            radius: parent.radius
                            color: root.muted ? Theme.muted : Theme.primary
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !root.iconOnly && root.kind !== "profile"
                        width: 40
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(root.value * 100) + "%"
                        color: root.muted ? Theme.muted : Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                }

                TextMetrics {
                    id: glyphMetrics

                    font.family: root.glyphFont
                    font.pixelSize: root.glyphSize
                    text: root.glyph()
                }

                FontMetrics {
                    id: glyphFontMetrics

                    font.family: root.glyphFont
                    font.pixelSize: root.glyphSize
                }
            }
        }
    }
}
