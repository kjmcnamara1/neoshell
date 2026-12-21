pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.config
import qs.services
import qs.theme
import qs.modules.bar.widgets

// One screen's full-width bar strip, its popup surface and a click catcher that
// closes the popup. Sections: left · centerLeft | center | centerRight · right;
// the center group sits at the exact middle whatever its neighbours hold.
GlassWindow {
    id: win

    required property ShellScreen modelData
    required property var owner

    readonly property int barHeight: owner.barHeight
    readonly property var popupWidget: owner.openWidget && owner.openWidget.bar === win ? owner.openWidget : null
    readonly property BarPopup popupContent: popupLoader.item as BarPopup
    // Pointer over the centerLeft group: its idle indicators show (muted).
    readonly property bool revealHover: revealArea.hovered
    readonly property bool scrollWorkspaces: Config.get("bar.scrollWorkspaces", true)
    readonly property bool scrollColumns: Config.get("bar.scrollColumns", true)
    property real wheelY: 0
    property real wheelX: 0

    // Widget under the pointer (see BarWidget's hover handler) and whether it
    // has been hovered long enough for its name tooltip to show.
    property var tipWidget: null
    property bool tipReady: false

    function tip(w: var, on: bool): void {
        if (on) {
            tipWidget = w;
            tipReady = false;
            tipTimer.restart();
        } else if (tipWidget === w) {
            tipWidget = null;
            tipReady = false;
            tipTimer.stop();
        }
    }

    Timer {
        id: tipTimer

        interval: 400
        onTriggered: win.tipReady = true
    }

    readonly property real tipX: {
        const w = tipWidget;
        if (!w)
            return 8;
        const x = w.mapToItem(null, 0, 0).x + w.width / 2 - tipPanel.width / 2;
        return Math.max(8, Math.min(width - tipPanel.width - 8, x));
    }

    // Wheel anywhere on the bar, one step per 120 units (a notch; touchpads
    // add up): up/down = this screen's workspace above/below, sideways or
    // Shift+wheel = column focus left/right.
    function wheel(event: var): void {
        let dx = event.angleDelta.x, dy = event.angleDelta.y;
        if ((event.modifiers & Qt.ShiftModifier) && dx === 0) {
            dx = dy;
            dy = 0;
        }
        if (scrollColumns && dx !== 0) {
            wheelX += dx;
            while (Math.abs(wheelX) >= 120) {
                const s = wheelX > 0 ? 1 : -1;
                wheelX -= 120 * s;
                Compositor.focusColumn(s > 0 ? -1 : 1);
            }
        }
        if (scrollWorkspaces && dy !== 0) {
            wheelY += dy;
            while (Math.abs(wheelY) >= 120) {
                const s = wheelY > 0 ? 1 : -1;
                wheelY -= 120 * s;
                Compositor.stepWorkspace(modelData.name, -s);
            }
        }
    }

    // Visible widgets in bar order.
    function widgets(): var {
        const out = [];
        for (const rep of [leftRep, centerLeftRep, centerRep, centerRightRep, rightRep])
            for (let i = 0; i < rep.count; i++) {
                const w = (rep.itemAt(i) as Loader)?.item as BarWidget;
                if (w && w.shown)
                    out.push(w);
            }
        return out;
    }

    function widgetById(id: string): var {
        return widgets().find(w => w.widgetId === id) ?? null;
    }

    function togglePopup(widget: var): void {
        owner.togglePopup(widget);
    }

    // Tab / Shift+Tab: the next popup-bearing widget's popup.
    function cyclePopup(dir: int): void {
        const ws = widgets().filter(w => w.popup !== null);
        const i = ws.indexOf(popupWidget);
        if (ws.length > 0)
            owner.togglePopup(ws[(i + dir + ws.length) % ws.length]);
    }

    // The popup's hints: the header's while a header control is selected, plus
    // "up → header" when k would enter it.
    function hintItems(): var {
        const p = popupContent;
        if (!p)
            return [];
        if (p.hsel >= 0)
            return p.headerHints;
        return p.hints;
    }

    function popupKey(name: string, count: int): void {
        const p = popupContent;
        if (!p)
            return;
        if (name === "help") {
            hints.visible = !hints.visible;
            return;
        }
        if (p.headerKey(name, count) || p.key(name, count))
            return;
        if (name === "down" || name === "up")
            p.current = Math.max(0, Math.min(p.count - 1, p.current + (name === "down" ? count : -count)));
        else if (name === "first")
            p.current = 0;
        else if (name === "last")
            p.current = p.count - 1;
        else if (name === "activate")
            p.activate(p.current);
        else if (name === "left" || name === "right")
            p.adjust(p.current, name === "left" ? -count : count);
        else if (name === "next_section" || name === "prev_section")
            cyclePopup(name === "next_section" ? 1 : -1);
    }

    module: "bar"
    glass: panel
    screen: modelData
    visible: !owner.hidden
    anchors.top: true
    anchors.left: true
    anchors.right: true
    implicitHeight: barHeight
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: barHeight
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    BarWidgets {
        id: registry

        bar: win
    }

    Component {
        id: slot

        Loader {
            required property string modelData

            sourceComponent: registry.get(modelData)
            visible: (item as BarWidget)?.shown ?? false
            onLoaded: (item as BarWidget).widgetId = modelData
        }
    }

    GlassPanel {
        id: panel

        anchors.fill: parent
        radius: 0
        flush: true

        // The gaps between widgets: wheel only (widgets forward theirs).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: event => win.wheel(event)
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 4
            height: parent.height

            Repeater {
                id: leftRep

                model: win.owner.left
                delegate: slot
            }
        }

        Row {
            id: centerRow

            anchors.centerIn: parent
            height: parent.height

            Repeater {
                id: centerRep

                model: win.owner.center
                delegate: slot
            }
        }

        // Hover zone as wide as all centerLeft widgets would be, so hidden
        // indicators can be revealed even while none of them takes space.
        Item {
            anchors.right: centerRow.left
            height: parent.height
            width: Math.max(centerLeftRow.width, win.owner.centerLeft.length * win.barHeight)

            HoverHandler {
                id: revealArea
            }

            Row {
                id: centerLeftRow

                anchors.right: parent.right
                height: parent.height

                Repeater {
                    id: centerLeftRep

                    model: win.owner.centerLeft
                    delegate: slot
                }
            }
        }

        Row {
            anchors.left: centerRow.right
            height: parent.height

            Repeater {
                id: centerRightRep

                model: win.owner.centerRight
                delegate: slot
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 4
            height: parent.height

            Repeater {
                id: rightRep

                model: win.owner.right
                delegate: slot
            }
        }
    }

    // Below the bar (respects its exclusive zone), above windows: a click
    // anywhere else closes the open popup.
    PanelWindow {
        screen: win.modelData
        visible: win.visible && win.owner.openWidget !== null
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.namespace: "neoshell:bar-dismiss"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: win.owner.close()
        }
    }

    // Popups are their own glass surface under the widget; it takes the
    // keyboard while open (Esc/q closes, Tab moves to the next popup).
    GlassWindow {
        id: popupWin

        // The widget whose popup is on screen: follows win.popupWidget, but
        // holds the last one while the popup fades out after closing.
        property var shownWidget: null
        readonly property var wantedWidget: win.visible ? win.popupWidget : null
        property GlassFade fade: GlassFade {
            target: popupPanel
            onFinished: if (!popupWin.wantedWidget)
                popupWin.shownWidget = null
        }
        onWantedWidgetChanged: {
            if (wantedWidget) {
                const wasHidden = shownWidget === null;
                shownWidget = wantedWidget;
                if (wasHidden)
                    fade.fadeIn();
                else if (!fade.showing) { // reopened mid fade-out
                    fade.showing = true;
                    fade.restart();
                }
            } else if (shownWidget) {
                fade.fadeOut();
            }
        }

        readonly property real anchorX: {
            const w = shownWidget;
            if (!w)
                return 0;
            const x = w.mapToItem(null, 0, 0).x + w.width / 2 - popupPanel.width / 2;
            return Math.max(8, Math.min(win.width - popupPanel.width - 8, x));
        }

        module: "bar-popup"
        glass: popupPanel
        shadow: Theme.shadow
        screen: win.modelData
        visible: shownWidget !== null
        anchors.top: true
        anchors.left: true
        // The linter cannot resolve Quickshell's Margins value type across modules.
        margins.left: anchorX - inset // qmllint disable missing-property
        margins.top: 6 - inset // qmllint disable missing-property
        implicitWidth: popupPanel.width + 2 * inset
        implicitHeight: popupPanel.height + 2 * inset
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        onVisibleChanged: {
            hints.visible = true;
            vimNav.reset();
        }

        VimNav {
            id: vimNav

            hasInput: win.popupContent ? win.popupContent.hasInput : false
            tables: {
                const k = Config.get("keys", ({}));
                return Object.assign({}, k, {
                    normal: Object.assign({}, k.normal, k.popup)
                });
            }
            onAction: (name, count) => win.popupKey(name, Math.max(1, count))
            onCloseRequested: {
                if (!win.popupContent?.cancel())
                    win.owner.close();
            }
        }

        GlassPanel {
            id: popupPanel

            x: popupWin.inset
            y: popupWin.inset
            transformOrigin: Item.Top
            padding: Theme.popupPadding
            width: column.width + 2 * padding
            height: column.implicitHeight + 2 * padding

            Item {
                focus: vimNav.mode === "normal"
                Keys.onPressed: event => vimNav.handle(event)
            }

            Column {
                id: column

                width: win.popupContent ? win.popupContent.width : 0
                spacing: 10

                Loader {
                    id: popupLoader

                    active: popupWin.visible
                    // INSERT: the popup's text field (a FocusScope chain) gets the keys.
                    focus: vimNav.mode === "insert"
                    sourceComponent: popupWin.shownWidget ? popupWin.shownWidget.popup : null
                    onLoaded: {
                        const p = item as BarPopup;
                        p.widget = popupWin.shownWidget;
                        p.nav = vimNav;
                        vimNav.reset();
                    }
                }

                PopupRule {
                    visible: hints.visible
                }

                KeyHints {
                    id: hints

                    nav: vimNav
                    width: parent.width
                    items: win.hintItems().concat([
                        {
                            action: "help",
                            label: "hide"
                        }
                    ])
                }
            }
        }
    }

    // Name of the hovered widget, just under the bar. Click-through and
    // never takes the keyboard; hidden while a popup is open.
    GlassWindow {
        id: tipWin

        module: "bar-tooltip"
        glass: tipPanel
        screen: win.modelData
        visible: win.visible && win.tipWidget !== null && win.tipReady && !win.popupWidget && win.tipWidget.shown && win.tipWidget.revealed
        anchors.top: true
        anchors.left: true
        // The linter cannot resolve Quickshell's Margins value type across modules.
        margins.left: win.tipX // qmllint disable missing-property
        margins.top: win.barHeight + 6 // qmllint disable missing-property
        implicitWidth: tipPanel.width
        implicitHeight: tipPanel.height
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {} // click-through

        GlassPanel {
            id: tipPanel

            padding: Theme.s(8)
            radius: Theme.s(6)
            width: tipText.implicitWidth + 2 * padding
            height: tipText.implicitHeight + 2 * padding

            PopupText {
                id: tipText

                anchors.centerIn: parent
                text: win.tipWidget ? win.tipWidget.label : ""
            }
        }
    }
}
