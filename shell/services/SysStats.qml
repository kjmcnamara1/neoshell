pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "sysstat.js" as S

// CPU and memory usage sampled from /proc every 2 s, with a short history for
// the popups' graphs. Levels use `[bar] cpuWarn/cpuUrgent/memWarn/memUrgent`.
Singleton {
    id: root

    readonly property int historySize: 60
    property real cpu: 0
    property real mem: 0
    property var memory: ({
            total: 0,
            used: 0,
            swapTotal: 0,
            swapUsed: 0
        })
    property var cpuHistory: []
    property var memHistory: []
    property var lastStat: null

    function level(kind: string, v: real): string {
        return S.level(v, Config.get("bar." + kind + "Warn", 0.7), Config.get("bar." + kind + "Urgent", 0.9));
    }

    function gib(bytes: real): string {
        return S.gib(bytes);
    }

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
            root.cpuHistory = S.push(root.cpuHistory, root.cpu, root.historySize);
        }
    }

    FileView {
        id: meminfo

        path: "/proc/meminfo"
        onLoaded: {
            root.memory = S.memInfo(text());
            root.mem = root.memory.total > 0 ? root.memory.used / root.memory.total : 0;
            root.memHistory = S.push(root.memHistory, root.mem, root.historySize);
        }
    }
}
