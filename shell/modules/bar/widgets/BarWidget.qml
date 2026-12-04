import QtQuick
import qs.theme

// Base of every bar widget: padding, the bar-focus ring, and mouse input.
// A widget with a `popup` opens it on click/Enter; otherwise click/Enter emit
// `triggered`. `scrolled(+1|-1)` fires per wheel notch.
Item {
    id: root

    property var bar: null // the BarWindow this widget lives in
    property bool shown: true
    property Component popup: null
    readonly property bool selected: bar !== null && bar.selectedWidget === root
    default property alias content: row.data
    property alias spacing: row.spacing
    property real wheelAcc: 0

    signal triggered
    signal scrolled(int steps)

    // Enter in bar focus mode on a widget without popup (barnav "activate").
    function activate(): void {
        triggered();
    }

    implicitWidth: row.implicitWidth + 16
    implicitHeight: bar ? bar.barHeight : 30
    visible: shown

    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: 6
        color: root.selected ? Qt.alpha(Theme.accent, 0.18) : "transparent"
        border.width: root.selected ? 1 : 0
        border.color: Theme.accent
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (root.popup && root.bar)
                root.bar.togglePopup(root);
            else
                root.triggered();
        }
        onWheel: wheel => {
            root.wheelAcc += wheel.angleDelta.y;
            while (Math.abs(root.wheelAcc) >= 120) {
                const s = root.wheelAcc > 0 ? 1 : -1;
                root.wheelAcc -= 120 * s;
                root.scrolled(s);
            }
        }
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 6
    }
}
