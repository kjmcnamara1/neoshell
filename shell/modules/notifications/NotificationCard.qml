pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.theme
import qs.services
import "../../services/notifs.js" as N

// One notification: icon/image, app · age, summary, body, action buttons, and
// the action picker when open. Popups time out here (hover pauses).
Item {
    id: root

    required property var rec
    property bool selected: false
    property bool showHeader: false // first card of its app group (history)
    property int groupSize: 1
    property real now: Date.now()
    property bool timed: false // popup: expire after Notifs.timeoutOf()
    property bool paused: false
    property int pickerIndex: -1 // >= 0: action picker open on this card
    readonly property bool isLive: Notifs.hasLive(rec.key)
    readonly property var liveObj: isLive ? Notifs.live[rec.key] : null
    readonly property var buttons: N.buttons(rec)
    readonly property string image: liveObj && liveObj.image ? String(liveObj.image) : ""
    readonly property string iconSource: {
        const i = rec.icon;
        if (!i)
            return "";
        if (i.startsWith("/"))
            return "file://" + i;
        if (i.indexOf("://") >= 0)
            return i;
        return Quickshell.iconPath(i, true);
    }
    readonly property color urgencyColor: rec.urgency === "critical" ? Theme.urgent : (rec.urgency === "low" ? Theme.muted : Theme.accent)

    signal clicked
    signal dismissed
    signal actionClicked(string id)

    implicitHeight: col.implicitHeight + 4

    Timer {
        interval: Math.max(1, Notifs.timeoutOf(root.rec.key))
        running: root.timed && Notifs.timeoutOf(root.rec.key) > 0 && !root.paused && !hover.hovered
        onTriggered: Notifs.hidePopup(root.rec.key)
    }

    HoverHandler {
        id: hover
    }

    Column {
        id: col

        width: parent.width
        spacing: 4

        Text {
            visible: root.showHeader
            width: parent.width
            topPadding: 6
            text: root.rec.app + (root.groupSize > 1 ? "  (" + root.groupSize + ")" : "")
            color: Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 2
            font.bold: true
            elide: Text.ElideRight
        }

        Rectangle {
            width: parent.width
            height: body.implicitHeight + 20
            radius: Theme.radius - 4
            color: root.selected ? Qt.alpha(Theme.accent, 0.16) : Qt.alpha(Theme.fg, 0.05)
            border.width: root.selected ? 1 : 0
            border.color: Theme.accent

            Rectangle {
                width: 3
                height: parent.height - 16
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                radius: 2
                color: root.urgencyColor
                visible: root.rec.urgency !== "normal"
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => mouse.button === Qt.RightButton ? root.dismissed() : root.clicked()
            }

            Row {
                id: body

                x: 12
                y: 10
                width: parent.width - 24
                spacing: 10

                Item {
                    width: 36
                    height: 36
                    visible: img.status === Image.Ready || ico.status === Image.Ready

                    Image {
                        id: img

                        anchors.fill: parent
                        source: root.image
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 72
                        sourceSize.height: 72
                        asynchronous: true
                    }

                    Image {
                        id: ico

                        anchors.fill: parent
                        visible: img.status !== Image.Ready
                        source: img.status === Image.Ready ? "" : root.iconSource
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 72
                        sourceSize.height: 72
                        asynchronous: true
                    }
                }

                Column {
                    width: parent.width - (img.status === Image.Ready || ico.status === Image.Ready ? 46 : 0)
                    spacing: 3

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: parent.width - age.implicitWidth - 6
                            text: root.rec.summary || root.rec.app
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            id: age

                            text: N.ago(root.rec.time, root.now)
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 3
                        }
                    }

                    Text {
                        visible: text !== ""
                        width: parent.width
                        text: root.rec.body
                        textFormat: Text.StyledText
                        wrapMode: Text.Wrap
                        maximumLineCount: root.selected ? 12 : 4
                        elide: Text.ElideRight
                        color: Theme.fg
                        opacity: 0.85
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 1
                    }

                    Flow {
                        visible: root.buttons.length > 0 && root.pickerIndex < 0
                        width: parent.width
                        spacing: 6
                        topPadding: 4

                        Repeater {
                            model: root.buttons

                            Rectangle {
                                id: btn

                                required property var modelData

                                width: label.implicitWidth + 16
                                height: label.implicitHeight + 8
                                radius: height / 2
                                color: Qt.alpha(Theme.fg, btnMouse.containsMouse && root.isLive ? 0.16 : 0.08)
                                opacity: root.isLive ? 1 : 0.5

                                Text {
                                    id: label

                                    anchors.centerIn: parent
                                    text: btn.modelData.label
                                    color: Theme.fg
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize - 2
                                }

                                MouseArea {
                                    id: btnMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: root.isLive
                                    onClicked: root.actionClicked(btn.modelData.id)
                                }
                            }
                        }
                    }

                    // Action picker (`a`): j/k, Enter invokes, Esc back.
                    Column {
                        visible: root.pickerIndex >= 0
                        width: parent.width
                        topPadding: 4
                        spacing: 2

                        Repeater {
                            model: root.pickerIndex >= 0 ? root.rec.actions : []

                            Rectangle {
                                id: pick

                                required property var modelData
                                required property int index

                                width: parent.width
                                height: pickLabel.implicitHeight + 8
                                radius: 6
                                color: pick.index === root.pickerIndex ? Qt.alpha(Theme.accent, 0.25) : "transparent"

                                Text {
                                    id: pickLabel

                                    x: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (pick.modelData.id === "default" ? "default: " : "") + pick.modelData.label
                                    color: root.isLive ? Theme.fg : Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize - 1
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
