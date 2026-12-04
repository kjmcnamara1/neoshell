pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// StatusNotifier items. Click activates (or opens the menu of menu-only items),
// right click opens the item's menu; Enter lists the items.
BarWidget {
    id: root

    // Item whose menu the next popup opens directly (right click); null lists items.
    property var menuItem: null

    function openMenu(item: var): void {
        menuItem = item;
        if (!(bar.popupWidget === root))
            bar.togglePopup(root);
    }

    shown: SystemTray.items.values.length > 0 // qmllint disable missing-property
    spacing: 8

    popup: Component {
        TrayPopup {
            widget: root
        }
    }

    Repeater {
        model: SystemTray.items

        IconImage {
            id: icon

            required property SystemTrayItem modelData

            anchors.verticalCenter: parent.verticalCenter
            implicitSize: 16
            source: modelData.icon

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton || icon.modelData.onlyMenu)
                        root.openMenu(icon.modelData);
                    else
                        icon.modelData.activate();
                }
            }
        }
    }
}
