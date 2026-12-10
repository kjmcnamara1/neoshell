import QtQuick
import qs.theme

// Base of every bar widget: padding, hover/open highlight, pointer cursor, mouse.
// Hover also reports the widget to the bar, which shows `label` (the widget's
// name, from its [bar] id) in a small tooltip under the bar.
// A widget with a `popup` opens it on click; otherwise click emits `triggered`.
// `idle` widgets (the indicators left of the clock) take no space until the
// pointer is over their group, then slide in drawn in `tint` (muted), so the
// active ones always sit against the clock. With `ownsWheel`, `scrolled(+1|-1)`
// fires per vertical wheel notch; otherwise the bar handles the wheel. Right
// click emits `rightClicked`, middle click `middleClicked`.
Item {
    id: root

    property var bar: null // the BarWindow this widget lives in
    property string widgetId: "" // its [bar] id, set by the bar
    property bool shown: true
    property Component popup: null
    property bool clickPopup: true // false: click emits `triggered` even with a popup
    property bool idle: false
    readonly property bool revealed: !idle || (bar !== null && bar.revealHover)
    readonly property real fullWidth: row.implicitWidth + Theme.s(16)
    readonly property bool open: bar !== null && bar.popupWidget === root
    readonly property color tint: idle ? Theme.muted : Theme.fg
    // Display name for the hover tooltip, derived from the [bar] id.
    readonly property string label: {
        const names = {
            ai: "AI",
            audio: "Audio",
            battery: "Battery",
            bluetooth: "Bluetooth",
            camera: "Camera",
            capslock: "Caps Lock",
            clock: "Clock",
            cpu: "CPU",
            idle: "Idle",
            logo: "Logo",
            media: "Media",
            mem: "Memory",
            mic: "Microphone",
            network: "Network",
            nightlight: "Night Light",
            notifications: "Notifications",
            shortcuts: "Keyboard shortcuts",
            tailscale: "Tailscale",
            title: "Window title",
            tray: "Tray",
            updates: "Updates",
            vpn: "VPN",
            weather: "Weather",
            windows: "Windows",
            workspaces: "Workspaces"
        };
        return names[widgetId] ?? widgetId.charAt(0).toUpperCase() + widgetId.slice(1);
    }
    readonly property alias hovered: mouse.containsMouse
    default property alias content: row.data
    property alias spacing: row.spacing
    property real wheelAcc: 0
    // true: vertical wheel emits `scrolled`; false: it goes to the bar
    // (workspaces). Sideways / Shift+wheel always goes to the bar (columns).
    property bool ownsWheel: false

    signal triggered
    signal rightClicked
    signal middleClicked
    signal scrolled(int steps)

    function togglePopup(): void {
        if (bar)
            bar.togglePopup(root);
    }

    implicitWidth: revealed ? fullWidth : 0
    implicitHeight: bar ? bar.barHeight : 40
    visible: shown
    clip: !revealed || widthAnim.running

    Behavior on implicitWidth {
        NumberAnimation {
            id: widthAnim

            duration: Theme.dur(160)
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 5
        anchors.bottomMargin: 5
        radius: height / 2
        visible: root.revealed
        color: root.open ? Qt.alpha(Theme.primary, 0.18) : mouse.containsMouse ? Qt.alpha(Theme.fg, 0.08) : "transparent"
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => {
            if (m.button === Qt.RightButton)
                root.rightClicked();
            else if (m.button === Qt.MiddleButton)
                root.middleClicked();
            else if (root.popup && root.clickPopup)
                root.togglePopup();
            else
                root.triggered();
        }
        onWheel: wheel => {
            const sideways = wheel.angleDelta.x !== 0 || (wheel.modifiers & Qt.ShiftModifier);
            if (!root.ownsWheel || sideways) {
                if (root.bar)
                    root.bar.wheel(wheel);
                return;
            }
            root.wheelAcc += wheel.angleDelta.y;
            while (Math.abs(root.wheelAcc) >= 120) {
                const s = root.wheelAcc > 0 ? 1 : -1;
                root.wheelAcc -= 120 * s;
                root.scrolled(s);
            }
        }
    }

    // HoverHandler (not mouse.containsMouse) so hovering a sub-item with its
    // own MouseArea (workspace pills, tray icons, …) still counts.
    HoverHandler {
        id: hover

        onHoveredChanged: if (root.bar)
            root.bar.tip(root, hovered);
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 6
        opacity: root.revealed ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.dur(120)
            }
        }
    }
}
