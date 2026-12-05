import QtQuick
import qs.theme

// One "‹ value ›" row inside AuthCard (greeter user/session, polkit identity).
// Keyboard: h/l cycle it while `selected`. Mouse: the arrows emit cycled(∓1),
// the rest emits activated() (session: open the list). Hover looks exactly
// like keyboard selection. `editable` puts a text field in the middle (greeter
// user name): a click places the cursor and emits activated(), a double click
// selects the whole name; `editing` makes it writable. The surface owns state.
Rectangle {
    id: root

    property string label: ""
    property string value: ""
    property string hint: "" // muted text after the value (a user's full name)
    property bool selected: false
    // Arrows only when there is something to cycle to.
    property bool cycles: true
    property bool editable: false
    property bool editing: false
    property VimNavCore nav: null
    readonly property alias field: input
    readonly property bool hovered: hov.hovered
    readonly property bool hot: selected || hovered

    signal cycled(int delta)
    signal activated

    width: parent ? parent.width : 300
    height: 36
    radius: height / 2
    color: root.hot || root.editing ? Qt.alpha(Theme.primary, 0.2) : Qt.alpha(Theme.bg, 0.25)
    border.width: root.editing ? 2 : 1
    border.color: root.editing ? Theme.primary : root.hot ? Qt.alpha(Theme.primary, 0.6) : Qt.alpha(Theme.fg, 0.08)

    Behavior on color {
        ColorAnimation {
            duration: Theme.dur(120)
        }
    }

    HoverHandler {
        id: hov

        cursorShape: root.editable ? Qt.IBeamCursor : Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.activated()
    }

    Text {
        id: labelText

        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 2
    }

    Text {
        id: prev

        anchors.left: labelText.right
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: "‹"
        visible: root.cycles
        color: root.hot ? Theme.primary : Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 2

        MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            cursorShape: Qt.PointingHandCursor
            onClicked: root.cycled(-1)
        }
    }

    Text {
        id: next

        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: "›"
        visible: root.cycles
        color: root.hot ? Theme.primary : Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 2

        MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            cursorShape: Qt.PointingHandCursor
            onClicked: root.cycled(1)
        }
    }

    Item {
        id: middle

        anchors.left: prev.right
        anchors.leftMargin: 10
        anchors.right: next.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height

        Text {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width)
            visible: !root.editable
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.value
            color: root.hot ? Theme.fg : Qt.alpha(Theme.fg, 0.85)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: root.hot
        }

        VimTextField {
            id: input

            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(Math.max(contentWidth + 4, 40), parent.width - (hintText.visible ? hintText.implicitWidth + 8 : 0))
            visible: root.editable
            nav: root.nav
            readOnly: !root.editing
            clip: true
            horizontalAlignment: TextInput.AlignHCenter
            color: Theme.fg
            selectionColor: Theme.primary
            selectByMouse: true
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: root.hot || root.editing

            TapHandler {
                onTapped: root.activated()
                onDoubleTapped: input.selectAll()
            }
        }

        Text {
            id: hintText

            anchors.left: input.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            visible: root.editable && root.hint !== "" && root.hint !== input.text
            text: root.hint
            color: Theme.muted
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
