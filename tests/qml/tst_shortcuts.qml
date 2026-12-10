import QtQuick
import QtTest
import "../../shell/services/shortcuts.js" as S

TestCase {
    name: "Shortcuts"

    function test_toggle() {
        let m = {};
        m = S.toggled(m, "aa");
        compare(S.inhibited(m, "aa"), true);
        compare(S.inhibited(m, "bb"), false);
        m = S.toggled(m, "aa");
        compare(S.inhibited(m, "aa"), false);
        // niri window ids are ints; the map keys them as strings
        m = S.toggled(m, 7);
        compare(S.inhibited(m, 7), true);
        compare(S.inhibited(m, "7"), true);
    }

    function test_prune() {
        const m = S.toggled(S.toggled({}, "aa"), "bb");
        compare(S.pruned(m, [
            {
                id: "aa"
            },
            {
                id: "cc"
            }
        ]), {
            aa: true
        });
        // unchanged maps keep their identity (no binding churn)
        verify(S.pruned(m, [
            {
                id: "aa"
            },
            {
                id: "bb"
            }
        ]) === m);
    }

    function test_noFocus() {
        compare(S.inhibited({
            "": true
        }, null), false);
        compare(S.inhibited({}, undefined), false);
    }
}
