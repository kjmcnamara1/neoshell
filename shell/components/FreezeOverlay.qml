pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "freeze.js" as F

// A frozen frame on every output: one fullscreen Overlay-layer surface per screen
// (namespace neoshell:<module>) showing a non-live ScreencopyView taken at open,
// all keyboard Exclusive; `keyScreen` follows the one niri focuses. Holds no mode
// logic: it reports the pointer and keys in global logical points through its
// signals, and the user moves `cursorX/Y` and draws through `decoration` (one instance per output; it gets
// `frame` = {screen, view, x, y} once that output's frame is captured).
// hjkl/arrows nudge by plainStep, HJKL/Shift+arrows by shiftStep; Esc/q/right
// click cancel.
Scope {
    id: root

    required property string module
    property bool active: false
    property ShellScreen keyScreen: null
    property real cursorX: 0
    property real cursorY: 0
    property int plainStep: 20
    property int shiftStep: 1
    property Component decoration: null
    // Outputs as {name, x, y, width, height} in global logical points.
    readonly property var outputs: Quickshell.screens.map(s => ({
                name: s.name,
                x: s.x,
                y: s.y,
                width: s.width,
                height: s.height
            }))
    readonly property var bounds: F.bounds(outputs)

    signal hovered(real x, real y)
    signal nudged(real dx, real dy)
    signal pressed(real x, real y)
    signal released(real x, real y)
    signal cancelled
    // Any key the overlay does not handle itself (a QML KeyEvent).
    signal key(var event)

    function handleKey(event: var): void {
        const k = F.overlayKey(event.key, event.text, (event.modifiers & Qt.ShiftModifier) !== 0, plainStep, shiftStep);
        if (k && k.cmd === "cancel")
            cancelled();
        else if (k)
            nudged(k.dx, k.dy);
        else
            key(event);
        event.accepted = true;
    }

    Variants {
        model: root.active ? Quickshell.screens : []

        PanelWindow {
            id: win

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
            WlrLayershell.namespace: "neoshell:" + root.module
            // niri only honours Exclusive on the active output (which follows the pointer),
            // so every output's frame asks for the keyboard and keyScreen tracks who got it.
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            ScreencopyView {
                id: view

                anchors.fill: parent
                captureSource: win.modelData
                live: false
                paintCursor: false
            }

            // Only after the capture: anything drawn earlier would be in the frame.
            Loader {
                anchors.fill: parent
                active: view.hasContent && root.decoration !== null
                sourceComponent: root.decoration
                onLoaded: item.frame = { // qmllint disable missing-property
                    screen: win.modelData,
                    view: view,
                    x: win.modelData.x,
                    y: win.modelData.y
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.CrossCursor
                onPositionChanged: m => root.hovered(win.modelData.x + m.x, win.modelData.y + m.y)
                onPressed: m => {
                    if (m.button === Qt.RightButton)
                        root.cancelled();
                    else
                        root.pressed(win.modelData.x + m.x, win.modelData.y + m.y);
                }
                onReleased: m => {
                    if (m.button === Qt.LeftButton)
                        root.released(win.modelData.x + m.x, win.modelData.y + m.y);
                }
            }

            Item {
                readonly property bool keyboardFocused: Window.active
                onKeyboardFocusedChanged: if (keyboardFocused)
                    root.keyScreen = win.modelData

                anchors.fill: parent
                focus: true
                Keys.onPressed: event => root.handleKey(event)
            }
        }
    }
}
