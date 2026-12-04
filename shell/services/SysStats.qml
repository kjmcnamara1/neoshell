pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "sysstat.js" as S

// CPU and memory usage (0–1), sampled from /proc every 2 s.
Singleton {
    id: root

    property real cpu: 0
    property real mem: 0
    property var lastStat: null

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: 2000
        onTriggered: {
            stat.reload();
            meminfo.reload();
        }
    }

    FileView {
        id: stat

        path: "/proc/stat"
        onLoaded: {
            const cur = S.parseStat(text());
            root.cpu = S.cpuUsage(root.lastStat, cur);
            root.lastStat = cur;
        }
    }

    FileView {
        id: meminfo

        path: "/proc/meminfo"
        onLoaded: root.mem = S.memUsage(text())
    }
}
