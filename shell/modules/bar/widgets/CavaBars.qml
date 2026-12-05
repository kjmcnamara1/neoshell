pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.theme

// Small cava visualiser (raw ascii output). Runs only while `active`; flat
// otherwise (paused, muted).
Row {
    id: root

    property bool active: false
    property int bars: 6
    property real barWidth: 3
    property real maxHeight: 16
    property color color: Theme.primary
    property var values: []

    spacing: 2
    height: maxHeight
    onActiveChanged: if (!active)
        values = []

    Process {
        running: root.active
        command: ["sh", "-c", 'cfg="${XDG_RUNTIME_DIR:-/tmp}/neoshell-cava-$$.conf"; trap \'rm -f "$cfg"\' EXIT; printf "[general]\\nbars = %s\\nframerate = 30\\nautosens = 1\\n[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 100\\nbar_delimiter = 59\\nframe_delimiter = 10\\n" "$1" > "$cfg"; cava -p "$cfg"', "sh", String(root.bars)]
        stdout: SplitParser {
            onRead: line => root.values = line.split(";").filter(s => s !== "").map(Number)
        }
    }

    Repeater {
        model: root.bars

        Rectangle {
            required property int index

            anchors.bottom: parent.bottom
            width: root.barWidth
            radius: width / 2
            height: Math.max(2, root.maxHeight * Math.min(100, root.values[index] || 0) / 100)
            color: root.color
        }
    }
}
