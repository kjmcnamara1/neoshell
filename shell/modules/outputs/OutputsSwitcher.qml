pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services
import "outputsview.js" as V

// Monitor-profile switcher (neoshell:outputs), opened by `nsh outputs toggle`.
// Left: the selected profile's layout as scaled rectangles (the live layout when
// there are no profiles). Right: profiles; j/k select, Enter apply, n saves the
// current layout as a new profile, dd deletes a saved one, y copies its TOML.
// shortcut: no edit mode yet (spec §8.8 Tab/hjkl/+-/m/r/Space); profiles are
// edited in config.toml or re-saved from the live layout.
Scope {
    id: root

    property ShellScreen screen: null
    property int sel: 0
    readonly property var profiles: Outputs.listing.profiles
    readonly property var selected: profiles.length > 0 ? profiles[Math.min(sel, profiles.length - 1)] : null
    // Live sizes by id, for profile outputs saved while disabled (no mode).
    readonly property var sizes: {
        const m = {};
        for (const o of Outputs.listing.current)
            m[o.id] = o.size;
        return m;
    }
    readonly property var shownOutputs: selected ? selected.outputs : Outputs.listing.current

    function act(name: string): void {
        const n = profiles.length;
        if (name === "down")
            sel = Math.min(n - 1, sel + 1);
        else if (name === "up")
            sel = Math.max(0, sel - 1);
        else if (name === "first")
            sel = 0;
        else if (name === "last")
            sel = Math.max(0, n - 1);
        else if (name === "new")
            Outputs.save(Outputs.freshName());
        else if (selected === null)
            return;
        else if (name === "activate")
            Outputs.apply(selected.name);
        else if (name === "dismiss")
            Outputs.remove(selected.name);
        else if (name === "yank")
            Outputs.yank(selected.name);
    }

    Connections {
        function onSwitcherOpenChanged(): void {
            if (Outputs.switcherOpen) {
                root.screen = Niri.focusedScreen();
                root.sel = Math.max(0, root.profiles.findIndex(p => p.name === Outputs.active));
            }
        }

        target: Outputs
    }

    LazyLoader {
        active: Outputs.switcherOpen

        GlassWindow {
            id: win

            module: "outputs"
            glass: panel
            screen: root.screen
            implicitWidth: 760
            implicitHeight: 460
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            VimNavCore {
                id: vimNav

                tables: ({
                        normal: Object.assign({}, Config.get("keys.normal", {}), Config.get("keys.outputs", {}))
                    })
                Component.onCompleted: reset()
                onCloseRequested: Outputs.switcherOpen = false
                onAction: (name, count) => {
                    if (name === "help")
                        hints.expanded = !hints.expanded;
                    else
                        for (let i = 0; i < count; i++)
                            root.act(name);
                }
            }

            GlassPanel {
                id: panel

                anchors.fill: parent
                padding: 18

                Item {
                    anchors.fill: parent
                    focus: true
                    Keys.onPressed: event => vimNav.handle(event)
                }

                Text {
                    id: title

                    text: "Monitor profiles"
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize + 4
                    font.bold: true
                }

                Text {
                    anchors.right: parent.right
                    anchors.baseline: title.baseline
                    text: Outputs.listing.match ? "connected set matches " + Outputs.listing.match : "no profile matches the connected set"
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 1
                }

                Item {
                    id: layoutBox

                    anchors.top: title.bottom
                    anchors.topMargin: 16
                    anchors.left: parent.left
                    width: 420
                    anchors.bottom: status.top
                    anchors.bottomMargin: 10

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius
                        color: Qt.alpha(Theme.fg, 0.04)
                    }

                    Repeater {
                        model: V.rects(root.shownOutputs, root.sizes, layoutBox.width - 24, layoutBox.height - 24)

                        Rectangle {
                            required property var modelData

                            x: 12 + modelData.x + 2
                            y: 12 + modelData.y + 2
                            width: Math.max(4, modelData.w - 4)
                            height: Math.max(4, modelData.h - 4)
                            radius: 6
                            color: Qt.alpha(Theme.accent, 0.22)
                            border.width: 1
                            border.color: Theme.accent

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 8
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: V.shortName(parent.modelData.id)
                                color: Theme.fg
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 1
                            }
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        text: root.selected ? root.selected.name : "live layout"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 2
                    }
                }

                ListView {
                    id: list

                    anchors.top: layoutBox.top
                    anchors.bottom: layoutBox.bottom
                    anchors.left: layoutBox.right
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    clip: true
                    model: root.profiles
                    currentIndex: root.sel

                    delegate: Rectangle {
                        id: row

                        required property var modelData
                        required property int index

                        width: ListView.view.width
                        height: 34
                        radius: 8
                        color: index === root.sel ? Qt.alpha(Theme.accent, 0.18) : "transparent"
                        border.width: index === root.sel ? 1 : 0
                        border.color: Theme.accent

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: (row.modelData.name === Outputs.active ? "● " : "  ") + row.modelData.name
                            color: row.modelData.name === Outputs.active ? Theme.accent : Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.outputs.length + " out · " + row.modelData.source
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 2
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.sel = row.index
                            onDoubleClicked: Outputs.apply(row.modelData.name)
                        }
                    }

                    Text {
                        visible: list.count === 0
                        anchors.centerIn: parent
                        text: "No profiles yet: n saves the current layout"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 1
                    }
                }

                Text {
                    id: status

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: hints.top
                    anchors.bottomMargin: 8
                    elide: Text.ElideMiddle
                    text: Outputs.lastError !== "" ? Outputs.lastError : "applies to " + Outputs.listing.target
                    color: Outputs.lastError !== "" ? Theme.urgent : Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }

                KeyHints {
                    id: hints

                    nav: vimNav
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    items: [
                        {
                            action: "down",
                            label: "move"
                        },
                        {
                            action: "activate",
                            label: "apply"
                        },
                        {
                            action: "new",
                            label: "save current"
                        },
                        {
                            action: "dismiss",
                            label: "delete"
                        },
                        {
                            action: "yank",
                            label: "copy TOML"
                        },
                        {
                            action: "close",
                            label: "close"
                        }
                    ]
                }
            }
        }
    }
}
