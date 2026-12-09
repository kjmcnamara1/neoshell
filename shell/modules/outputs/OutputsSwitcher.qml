pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services
import "outputsview.js" as V
import "outputsedit.js" as E

// Monitor-profile switcher (neoshell:outputs), opened by `nsh outputs toggle`.
// Left: the selected profile's layout as scaled rectangles (the live layout when
// there are no profiles). Right: profiles; j/k select, Enter apply, n saves the
// current layout as a new profile, i renames a saved one (cursor at the end;
// c clears the name first; Enter keeps, Esc cancels), dd deletes a saved one, y copies its TOML.
// `e` edits a copy of the selected profile (or the live layout): Tab picks the
// output, hjkl moves it 10 px snapping to neighbour edges (HJKL 1 px, no snap),
// +/- scale, m mode, r rotate, Space on/off, s saves (a config profile is saved
// as a new state profile). Every edit is previewed live with `niri msg output`
// (the screen holding the switcher is never turned off); Esc reverts the preview,
// s keeps it until the saved profile is applied or niri reloads its config.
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
    readonly property var modesById: {
        const m = {};
        for (const o of Outputs.listing.current)
            m[o.id] = o.modes || [];
        return m;
    }
    readonly property var connectors: {
        const m = {};
        for (const o of Outputs.listing.current)
            m[o.id] = o.connector;
        return m;
    }
    // umbriel preview override section per id (nsh-outputs render_umbriel's rule).
    readonly property var umbrielKeys: {
        const m = {};
        for (const o of Outputs.listing.current)
            m[o.id] = o.shared ? o.connector : o.id;
        return m;
    }
    readonly property var liveById: {
        const m = {};
        for (const o of Outputs.listing.current)
            m[o.id] = o;
        return m;
    }
    property var draft: null // outputs being edited, or null
    property var live: null // the layout before editing (what Esc restores)
    property var previewed: null // the layout the preview last sent
    property int editIndex: 0
    property bool hintsShown: true // `?` hides the hint row, as in bar popups
    property bool renaming: false
    property bool renameClear: false // `c`: start from an empty name
    property string renameText: ""
    readonly property bool editing: draft !== null
    readonly property var shownOutputs: editing ? draft : selected ? selected.outputs : Outputs.listing.current
    readonly property var editOut: editing && draft.length > 0 ? draft[Math.min(editIndex, draft.length - 1)] : null

    function startEdit(): void {
        live = E.copy(Outputs.listing.current);
        previewed = live;
        draft = E.copy(selected ? selected.outputs : Outputs.listing.current);
        editIndex = 0;
        Outputs.previewing = true;
    }

    function setDraft(next: var): void {
        draft = next;
        Outputs.preview(E.previewCommands(previewed, next, connectors, screen ? screen.name : "", Compositor.umbriel ? umbrielKeys : null));
        previewed = next;
    }

    function endEdit(revert: bool): void {
        if (revert)
            Outputs.preview(E.previewCommands(previewed, live, connectors, "", Compositor.umbriel ? umbrielKeys : null));
        draft = null;
        live = previewed = null;
        Outputs.previewing = false;
    }

    function edit(name: string): void {
        const i = Math.min(editIndex, draft.length - 1);
        if (i < 0)
            return;
        const dirs = {
            left: [-1, 0],
            right: [1, 0],
            up: [0, -1],
            down: [0, 1]
        };
        const parts = /^(select_|free_|fine_)?(left|right|up|down)$/.exec(name);
        if (parts) {
            const d = dirs[parts[2]], kind = parts[1] || "";
            if (kind === "select_")
                editIndex = E.neighbour(draft, i, d[0], d[1], sizes);
            else {
                const px = kind === "fine_" ? 1 : 10;
                setDraft(E.move(draft, i, d[0] * px, d[1] * px, sizes, kind === ""));
            }
        } else if (name === "next_section")
            editIndex = (i + 1) % draft.length;
        else if (name === "prev_section")
            editIndex = (i + draft.length - 1) % draft.length;
        else if (name === "scale_up" || name === "scale_down")
            setDraft(E.scale(draft, i, name === "scale_up" ? 1 : -1));
        else if (name === "rotate")
            setDraft(E.rotate(draft, i));
        else if (name === "toggle_output")
            setDraft(E.toggle(draft, i));
        else if (name === "focus_output") // no live preview: niri reads it only at startup
            draft = E.focus(draft, i);
        else if (name === "next_mode")
            setDraft(E.nextMode(draft, i, modesById[draft[i].id]));
        else if (name === "save") {
            Outputs.save(selected ? selected.name : Outputs.freshName(), draft, true); // config profiles are rewritten in config.toml
            endEdit(false);
        }
    }

    function act(name: string): void {
        if (name === "identify" && !renaming) {
            Outputs.identify();
            return;
        }
        if (renaming) {
            if (name === "activate") {
                const to = renameText.trim();
                if (to !== "" && to !== selected.name)
                    Outputs.rename(selected.name, to);
                renaming = false;
            }
            return;
        }
        if (editing) {
            edit(name);
            return;
        }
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
            Outputs.save(Outputs.freshName(), null, false);
        else if (name === "edit")
            startEdit();
        else if (selected === null)
            return;
        else if (name === "activate")
            Outputs.apply(selected.name);
        else if (name === "dismiss")
            Outputs.remove(selected.name);
        else if (name === "yank")
            Outputs.yank(selected.name);
        else if (name === "insert" || name === "clear_name") {
            renameClear = name === "clear_name";
            renaming = true;
        }
    }

    Connections {
        function onSwitcherOpenChanged(): void {
            if (Outputs.switcherOpen) {
                root.hintsShown = true;
                root.screen = Compositor.focusedScreen();
                root.sel = Math.max(0, root.profiles.findIndex(p => p.name === Outputs.active));
            } else if (root.editing) {
                root.endEdit(true);
            }
        }

        target: Outputs
    }

    GlassLoader {
        open: Outputs.switcherOpen

        GlassWindow {
            id: win

            module: "outputs"
            glass: panel
            shadow: Theme.shadow
            screen: root.screen
            implicitWidth: 760 + 2 * inset
            implicitHeight: 460 + 2 * inset
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            VimNavCore {
                id: vimNav

                counts: !root.editing
                hasInput: root.renaming
                tables: ({
                        normal: root.editing ? Object.assign({
                            close: Config.get("keys.normal.close", ["Escape"])
                        }, Config.get("keys.outputs_edit", {})) : Object.assign({}, Config.get("keys.normal", {}), Config.get("keys.outputs", {})),
                        insert: Config.get("keys.insert", {})
                    })
                Component.onCompleted: reset()
                onCloseRequested: {
                    if (root.renaming)
                        root.renaming = false;
                    else if (root.editing)
                        root.endEdit(true);
                    else
                        Outputs.switcherOpen = false;
                }
                onAction: (name, count) => {
                    if (name === "help")
                        root.hintsShown = !root.hintsShown;
                    else
                        for (let i = 0; i < Math.max(1, count); i++)
                            root.act(name);
                }
            }

            GlassPanel {
                id: panel

                anchors.fill: parent
                anchors.margins: win.inset
                padding: 18

                Item {
                    anchors.fill: parent
                    focus: vimNav.mode === "normal"
                    Keys.onPressed: event => vimNav.handle(event)
                }

                Connections {
                    target: root

                    function onRenamingChanged(): void {
                        vimNav.reset();
                        if (!root.renaming)
                            vimNav.mode = "normal";
                    }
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
                            id: box

                            required property var modelData
                            readonly property var live: root.liveById[modelData.id] || null
                            readonly property string port: root.connectors[modelData.id] || ""
                            readonly property int number: Outputs.identifyNumbers[port] || 0

                            x: 12 + modelData.x + 2
                            y: 12 + modelData.y + 2
                            width: Math.max(4, modelData.w - 4)
                            height: Math.max(4, modelData.h - 4)
                            readonly property bool picked: root.editOut !== null && root.editOut.id === modelData.id

                            radius: 6
                            // disabled: grey and faded, but still outlined when picked
                            color: modelData.enabled ? Qt.alpha(Theme.primary, picked ? 0.4 : 0.22) : Qt.alpha(Theme.muted, picked ? 0.2 : 0.08)
                            border.width: picked ? 2 : 1
                            // accent2: focused at startup (`focus`); the picked one is the thicker border
                            border.color: modelData.focus ? Theme.accent2 : picked ? Theme.fg : modelData.enabled ? Theme.primary : Qt.alpha(Theme.muted, 0.5)
                            z: modelData.enabled ? 1 : 0

                            Text { // port
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 3
                                elide: Text.ElideRight
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.margins: 5
                                width: parent.width - 10 - (badge.visible ? badge.width + 4 : 0)
                                text: box.port
                                color: Theme.info
                            }

                            Rectangle { // identify number, as on screen
                                id: badge

                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 4
                                visible: box.number > 0
                                width: Theme.fontSize + 4
                                height: width
                                radius: width / 2
                                color: Outputs.identifyColor(Math.max(1, box.number))

                                Text {
                                    anchors.centerIn: parent
                                    text: box.number
                                    color: Theme.bg
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize - 3
                                    font.bold: true
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 8
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: V.displayName(box.modelData.id, box.live)
                                color: box.modelData.enabled ? Theme.fg : Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 1
                            }

                            Text { // serial
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 3
                                elide: Text.ElideRight
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.margins: 5
                                width: parent.width - 10 - (box.modelData.enabled ? 0 : offLabel.width + 4)
                                text: box.live ? box.live.serial : String(box.modelData.id).split(" ").pop()
                                color: Theme.muted
                            }

                            Text {
                                id: offLabel
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 3
                                elide: Text.ElideRight

                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 5
                                visible: !box.modelData.enabled
                                text: "off"
                                color: Theme.muted
                            }
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        text: (root.editing ? "editing " : "") + (root.selected ? root.selected.name : "live layout")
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
                        color: index === root.sel ? Qt.alpha(Theme.primary, 0.18) : "transparent"
                        border.width: index === root.sel ? 1 : 0
                        border.color: Theme.primary

                        readonly property bool editingName: root.renaming && index === root.sel

                        VimTextField {
                            id: nameField

                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.editingName
                            nav: vimNav
                            color: Theme.fg
                            selectionColor: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            validator: RegularExpressionValidator {
                                regularExpression: /[A-Za-z0-9_-]*/
                            }
                            onTextChanged: if (row.editingName)
                                root.renameText = text
                            onVisibleChanged: if (visible) {
                                text = root.renameClear ? "" : row.modelData.name;
                                cursorPosition = text.length;
                                forceActiveFocus();
                            }
                        }

                        Text {
                            visible: !row.editingName
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: (row.modelData.name === Outputs.active ? "● " : "  ") + row.modelData.name
                            color: row.modelData.name === Outputs.active ? Theme.primary : Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }

                        Text {
                            visible: !row.editingName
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
                    text: root.editOut ? [V.shortName(root.editOut.id), root.editOut.enabled === false ? "off" : root.editOut.mode || "auto mode", "×" + (root.editOut.scale || 1), root.editOut.transform || "normal", (root.editOut.position || [0, 0]).join(",")].concat(root.editOut.focus ? ["focus"] : []).join("  ·  ") : Outputs.lastError !== "" ? Outputs.lastError : "applies to " + Outputs.listing.target
                    color: root.editing ? Theme.fg : Outputs.lastError !== "" ? Theme.urgent : Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }

                KeyHints {
                    id: hints

                    nav: vimNav
                    visible: root.hintsShown
                    height: visible ? implicitHeight : 0 // hidden: the layout box takes the room
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    items: root.renaming ? [
                        {
                            action: "activate",
                            label: "rename"
                        },
                        {
                            action: "normal",
                            label: "then Esc cancels"
                        }
                    ] : root.editing ? [
                        {
                            action: "next_section",
                            label: "next"
                        },
                        {
                            action: "left",
                            label: "move"
                        },
                        {
                            action: "free_left",
                            label: "no snap"
                        },
                        {
                            action: "fine_left",
                            label: "1 px"
                        },
                        {
                            action: "scale_up",
                            label: "scale"
                        },
                        {
                            action: "next_mode",
                            label: "mode"
                        },
                        {
                            action: "rotate",
                            label: "rotate"
                        },
                        {
                            action: "toggle_output",
                            label: "on/off"
                        },
                        {
                            action: "focus_output",
                            label: "startup focus"
                        },
                        {
                            action: "save",
                            label: "save"
                        },
                        {
                            action: "identify",
                            label: "identify"
                        },
                        {
                            action: "close",
                            label: "revert"
                        },
                        {
                            action: "help",
                            label: "hide"
                        }
                    ] : [
                        {
                            action: "activate",
                            label: "apply"
                        },
                        {
                            action: "new",
                            label: "save current"
                        },
                        {
                            action: "insert",
                            label: "rename"
                        },
                        {
                            action: "clear_name",
                            label: "new name"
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
                            action: "edit",
                            label: "edit"
                        },
                        {
                            action: "identify",
                            label: "identify"
                        },
                        {
                            action: "close",
                            label: "close"
                        },
                        {
                            action: "help",
                            label: "hide"
                        }
                    ]
                }
            }
        }
    }
}
