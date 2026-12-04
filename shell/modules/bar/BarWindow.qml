pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.modules.bar.widgets
import "barnav.js" as BarNav

// One screen's bar strip plus its popup surface. Focus-mode state lives in the
// owner (Bar); this window renders it, feeds it keys and applies its effects.
GlassWindow {
    id: win

    required property ShellScreen modelData
    required property var owner

    readonly property int barHeight: owner.barHeight
    readonly property bool navHere: modelData !== null && owner.navOutput === modelData.name && owner.nav.mode !== "idle"
    readonly property bool keysHere: navHere && owner.keyboard
    // Visible widgets in bar order (left, center, right): barnav indexes these.
    readonly property var widgets: {
        const out = [];
        for (const rep of [leftRep, centerRep, rightRep])
            for (let i = 0; i < rep.count; i++) {
                const w = (rep.itemAt(i) as Loader)?.item as BarWidget;
                if (w && w.shown)
                    out.push(w);
            }
        return out;
    }
    readonly property var popups: widgets.map(w => w.popup !== null)
    readonly property var navState: navHere ? BarNav.normalize(owner.nav, {
        popups: popups,
        items: 1e9
    }) : BarNav.idle()
    readonly property var selectedWidget: navState.mode === "idle" ? null : widgets[navState.widget] ?? null
    readonly property var popupWidget: navState.mode === "popup" ? selectedWidget : null
    readonly property BarPopup popupContent: popupLoader.item as BarPopup
    readonly property int selectedItem: popupContent && navState.mode === "popup" ? Math.max(0, Math.min(navState.item, popupContent.count - 1)) : -1

    function navCtx(): var {
        return {
            popups: popups,
            items: popupContent ? popupContent.count : 0
        };
    }

    function togglePopup(widget: var): void {
        owner.togglePopup(win, widgets.indexOf(widget));
    }

    function closePopup(): void {
        owner.release();
    }

    function apply(effect: var): void {
        if (effect.item === undefined) {
            widgets[effect.widget]?.activate();
            return;
        }
        if (!popupContent)
            return;
        if (effect.type === "activate")
            popupContent.activate(effect.item);
        else if (effect.type === "adjust")
            popupContent.adjust(effect.item, effect.delta);
    }

    screen: modelData
    module: "bar"
    glass: panel
    visible: !owner.hidden
    anchors.top: true
    anchors.left: true
    anchors.right: true
    implicitHeight: barHeight
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: barHeight
    WlrLayershell.layer: WlrLayer.Top
    // Exclusive while in focus mode: niri does not give keyboard focus to an
    // already-mapped surface that switches to OnDemand. Esc/q releases it.
    WlrLayershell.keyboardFocus: keysHere ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    BarWidgets {
        id: registry

        bar: win
    }

    VimNav {
        id: vimNav

        onAction: (name, count) => {
            if (name === "help") {
                hints.expanded = !hints.expanded;
                return;
            }
            for (let i = 0; i < Math.max(1, count); i++)
                win.owner.step(name);
        }
        onCloseRequested: win.owner.step("close")
    }

    Component {
        id: slot

        Loader {
            required property string modelData

            sourceComponent: registry.get(modelData)
            visible: (item as BarWidget)?.shown ?? false
        }
    }

    GlassPanel {
        id: panel

        anchors.fill: parent
        radius: 0

        Item {
            id: keySink

            // Dropping keyboard focus (click elsewhere) leaves focus mode.
            readonly property bool windowActive: Window.active

            focus: true
            Keys.onPressed: event => vimNav.handle(event)
            onWindowActiveChanged: {
                if (!windowActive && win.keysHere)
                    win.owner.release();
            }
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
            anchors.centerIn: parent
            height: parent.height

            Repeater {
                id: centerRep

                model: win.owner.center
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

    // Popups are their own glass surface (never drawn inside the bar), placed
    // under the widget. Keyboard stays on the bar; this surface takes none.
    GlassWindow {
        id: popupWin

        readonly property real anchorX: {
            const w = win.popupWidget;
            if (!w)
                return 0;
            const x = w.mapToItem(null, 0, 0).x + w.width / 2 - popupPanel.width / 2;
            return Math.max(8, Math.min(win.width - popupPanel.width - 8, x));
        }

        module: "bar-popup"
        glass: popupPanel
        screen: win.modelData
        visible: win.visible && win.popupWidget !== null
        anchors.top: true
        anchors.left: true
        // The linter cannot resolve Quickshell's Margins value type across modules.
        margins.left: anchorX // qmllint disable missing-property
        margins.top: 6 // qmllint disable missing-property
        implicitWidth: popupPanel.width
        implicitHeight: popupPanel.height
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        GlassPanel {
            id: popupPanel

            padding: 12
            width: column.width + 2 * padding
            height: column.implicitHeight + 2 * padding

            Column {
                id: column

                width: win.popupContent ? win.popupContent.width : 0
                spacing: 10

                Loader {
                    id: popupLoader

                    active: popupWin.visible
                    sourceComponent: win.popupWidget ? win.popupWidget.popup : null
                }

                KeyHints {
                    id: hints

                    nav: vimNav
                    width: parent.width
                    visible: win.keysHere
                    items: win.popupContent ? win.popupContent.hints : []
                }
            }
        }

        Binding {
            target: popupLoader.item
            property: "current"
            value: win.selectedItem
            when: popupLoader.item !== null
        }
    }
}
