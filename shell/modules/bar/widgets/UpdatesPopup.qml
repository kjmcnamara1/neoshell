pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Pending updates by source; Enter on the first row runs them in a terminal
// (`[updates] command`), r checks again.
BarPopup {
    id: root

    readonly property var groups: [
        {
            title: "Packages",
            items: Updates.repo
        },
        {
            title: "AUR",
            items: Updates.aur
        },
        {
            title: "mise tools",
            items: Updates.mise
        }
    ].filter(g => g.items.length > 0)

    function activate(i: int): void {
        Updates.run();
        widget.bar.owner.close();
    }

    function key(name: string, count: int): bool {
        if (name !== "refresh")
            return false;
        Updates.check();
        return true;
    }

    width: 420
    count: 1
    hints: [
        {
            action: "activate",
            label: "update all"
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
                    topPadding: 8

                    PopupText {
                        text: group.modelData.title.toUpperCase() + "  " + group.modelData.items.length
                        size: -2
                        color: Theme.muted
                    }

                    Repeater {
                        model: group.modelData.items

                        Item {
                            id: item

                            required property var modelData

                            width: group.width
                            height: 22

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
