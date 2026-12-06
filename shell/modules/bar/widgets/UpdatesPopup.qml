pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Pending updates by source. Row 0 runs them all in a terminal (`[updates]
// command`); Enter on a package shows its details (modules/pkginfo: yay -Sii /
// mise tool). j/k, Ctrl+d/u, gg/G move, r checks again.
BarPopup {
    id: root

    readonly property var groups: [
        {
            title: "Packages",
            source: "repo",
            items: Updates.repo
        },
        {
            title: "AUR",
            source: "aur",
            items: Updates.aur
        },
        {
            title: "mise tools",
            source: "mise",
            items: Updates.mise
        }
    ].filter(g => g.items.length > 0)
    // Flat package list: row i + 1 in the popup is packages[i].
    readonly property var packages: [].concat(Updates.repo.map(p => ({
                source: "repo",
                name: p.name
            })), Updates.aur.map(p => ({
                source: "aur",
                name: p.name
            })), Updates.mise.map(p => ({
                source: "mise",
                name: p.name
            })))

    function activate(i: int): void {
        const p = i > 0 ? packages[i - 1] : null;
        widget.bar.owner.close(); // the info window takes the keyboard
        if (p)
            Updates.info(p.source, p.name);
        else
            Updates.run();
    }

    function key(name: string, count: int): bool {
        if (name === "refresh")
            Updates.check();
        else if (name === "half_down")
            current = Math.min(this.count - 1, current + 8 * count);
        else if (name === "half_up")
            current = Math.max(0, current - 8 * count);
        else
            return false;
        return true;
    }

    // Keep the selected package row in view.
    onCurrentChanged: {
        const it = current > 0 ? rowItems[current - 1] : null;
        if (!it) {
            flick.contentY = 0;
            return;
        }
        const y = it.mapToItem(list, 0, 0).y;
        if (y < flick.contentY)
            flick.contentY = y;
        else if (y + it.height > flick.contentY + flick.height)
            flick.contentY = y + it.height - flick.height;
    }

    property var rowItems: []

    width: Theme.s(420)
    count: 1 + packages.length
    hints: [
        {
            action: "activate",
            label: current === 0 ? "update all" : "details"
        },
        {
            action: "refresh",
            label: "check again"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    PopupRow {
        glyph: String.fromCodePoint(0xF06B0)
        label: Updates.busy ? "Checking…" : "Update all in a terminal"
        detail: Updates.count + " pending"
        selected: root.current === 0
        onClicked: root.activate(0)
    }

    Flickable {
        id: flick

        width: parent.width
        height: Math.min(contentHeight, 360)
        contentHeight: list.implicitHeight
        clip: true

        Column {
            id: list

            width: parent.width
            spacing: 2

            Repeater {
                model: root.groups

                Column {
                    id: group

                    required property var modelData

                    width: list.width

                    PopupSection {
                        text: group.modelData.title.toUpperCase() + "  " + group.modelData.items.length
                    }

                    Repeater {
                        model: group.modelData.items

                        Item {
                            id: item

                            required property var modelData
                            readonly property int row: 1 + root.packages.findIndex(p => p.source === group.modelData.source && p.name === modelData.name)
                            readonly property bool selected: root.current === row

                            width: group.width
                            height: 22
                            Component.onCompleted: {
                                const r = root.rowItems.slice();
                                r[row - 1] = this;
                                root.rowItems = r;
                            }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: -6
                                anchors.rightMargin: -6
                                radius: 6
                                color: Qt.alpha(Theme.primary, item.selected ? 0.22 : rowMouse.containsMouse ? 0.1 : 0)
                            }

                            MouseArea {
                                id: rowMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.activate(item.row)
                            }

                            PopupText {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width * 0.5
                                text: item.modelData.name
                                elide: Text.ElideRight
                            }

                            PopupText {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width * 0.5
                                horizontalAlignment: Text.AlignRight
                                text: item.modelData.from + " → " + item.modelData.to
                                color: Theme.muted
                                size: -1
                                elide: Text.ElideLeft
                            }
                        }
                    }
                }
            }
        }
    }

    Repeater {
        model: Updates.errors

        PopupText {
            required property string modelData

            width: root.width
            text: modelData
            color: Theme.urgent
            size: -2
            wrapMode: Text.Wrap
        }
    }
}
