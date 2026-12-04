import QtQuick
import QtTest
import "../../shell/services/sysstat.js" as S

TestCase {
    name: "SysStat"

    function test_parseStat() {
        const text = "cpu  100 0 50 800 50 0 0 0 0 0\ncpu0 1 2 3 4 5 6 7 8 9 10\nintr 1\n";
        compare(S.parseStat(text), {
            busy: 150,
            total: 1000
        });
        compare(S.parseStat(""), null);
        compare(S.parseStat("cpu0 1 2 3 4\n"), null);
    }

    function test_cpuUsage() {
        const a = {
            busy: 150,
            total: 1000
        };
        compare(S.cpuUsage(a, {
            busy: 200,
            total: 1100
        }), 0.5);
        compare(S.cpuUsage(null, a), 0);
        compare(S.cpuUsage(a, a), 0);
    }

    function test_memUsage() {
        compare(S.memUsage("MemTotal:       1000 kB\nMemFree:  10 kB\nMemAvailable:    250 kB\n"), 0.75);
        compare(S.memUsage("garbage"), 0);
    }
}
