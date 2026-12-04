pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Networking
import qs.theme

// Wi-Fi networks, connected first then by signal. Enter connects a known
// network or disconnects the connected one. No password entry in v1: unknown
// secured networks are listed but cannot be joined from here.
BarPopup {
    id: root

    readonly property var wifi: widget ? widget.wifi : null
    readonly property var networks: wifi ? wifi.networks.values.slice().sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength)) : []

    function activate(i: int): void {
        const n = networks[i];
        if (!n || n.stateChanging)
            return;
        if (n.connected)
            n.disconnect();
        else if (n.known || n.security === WifiSecurityType.Open)
            n.connect();
    }

    count: networks.length
    // Scan while the list is open.
    Component.onCompleted: {
        if (wifi)
            wifi.scannerEnabled = true;
    }
    Component.onDestruction: {
        if (wifi)
            wifi.scannerEnabled = false;
    }

    Text {
        visible: root.networks.length === 0
        text: Networking.wifiEnabled ? "Scanning…" : "Wi-Fi is off"
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    Repeater {
        model: root.networks

        PopupRow {
            required property var modelData
            required property int index

            glyph: String.fromCodePoint(root.widget.strengthGlyph(modelData.signalStrength))
            label: modelData.name
            detail: modelData.stateChanging ? "…" : modelData.connected ? "connected" : modelData.known ? "known" : modelData.security === WifiSecurityType.Open ? "open" : "needs password"
            active: modelData.connected
            dim: !modelData.connected && !modelData.known && modelData.security !== WifiSecurityType.Open
            selected: root.current === index
            onClicked: root.activate(index)
        }
    }
}
