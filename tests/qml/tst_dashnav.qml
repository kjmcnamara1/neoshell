import QtQuick
import QtTest
import "../../shell/modules/dashboard/dashnav.js" as D

TestCase {
    name: "DashNav"

    // overview(enterable) · calendar(enterable) · weather · media(enterable) · ai(enterable)
    readonly property var ctx: ({
            count: 5,
            enterable: [true, true, false, true, true]
        })

    function at(tab, level) {
        return {
            tab: tab,
            level: level
        };
    }

    function run(state, actions) {
        let r = {
            state: state,
            effect: null
        };
        for (const a of actions)
            r = D.step(r.state, a, ctx);
        return r;
    }

    function test_hlCycleTabsAndWrap() {
        compare(run(D.idle(), ["right"]).state, at(1, "tabs"));
        compare(run(D.idle(), ["left"]).state, at(4, "tabs"));
        compare(run(at(4, "tabs"), ["right"]).state, at(0, "tabs"));
        compare(run(D.idle(), ["right", "right", "left"]).effect, null);
    }

    function test_numbersPickTabsFromEitherLevel() {
        compare(run(D.idle(), ["tab_3"]).state, at(2, "tabs"));
        compare(run(at(1, "inner"), ["tab_5"]).state, at(4, "tabs"));
        // Beyond the registry: no change.
        compare(run(at(1, "inner"), ["tab_9"]).state, at(1, "inner"));
    }

    function test_enterWithJOrEnter() {
        compare(run(D.idle(), ["down"]), {
            state: at(0, "inner"),
            effect: {
                type: "enter"
            }
        });
        compare(run(at(3, "tabs"), ["activate"]).state, at(3, "inner"));
    }

    function test_tabWithoutContentStaysAtTabs() {
        compare(run(at(2, "tabs"), ["down"]), {
            state: at(2, "tabs"),
            effect: null
        });
        // A stale inner level on a non-enterable tab normalizes to tabs.
        compare(D.normalize(at(2, "inner"), ctx), at(2, "tabs"));
    }

    function test_innerForwardsHjklToTheTab() {
        for (const a of ["left", "right", "up", "down", "activate"])
            compare(run(at(1, "inner"), [a]), {
                state: at(1, "inner"),
                effect: {
                    type: "key",
                    action: a,
                    inner: true
                }
            });
    }

    function test_tabLevelForwardsOtherKeys() {
        for (const a of ["today", "prev_page", "next_section", "refresh", "up"])
            compare(run(at(1, "tabs"), [a]).effect, {
                type: "key",
                action: a,
                inner: false
            });
    }

    function test_escLeavesThenCloses() {
        compare(run(at(3, "inner"), ["close"]), {
            state: at(3, "tabs"),
            effect: {
                type: "leave"
            }
        });
        compare(run(at(3, "inner"), ["close", "close"]).effect, {
            type: "close"
        });
    }

    function test_selectAndIndexOf() {
        compare(D.select(9, ctx), at(4, "tabs"));
        compare(D.select(-2, ctx), at(0, "tabs"));
        const tabs = [{
                id: "overview"
            }, {
                id: "ai"
            }];
        compare(D.indexOf(tabs, "ai"), 1);
        compare(D.indexOf(tabs, "nope"), -1);
    }

    function test_emptyRegistry() {
        const empty = {
            count: 0,
            enterable: []
        };
        compare(D.step(D.idle(), "right", empty).state, at(0, "tabs"));
        compare(D.step(D.idle(), "close", empty).effect, {
            type: "close"
        });
    }
}
