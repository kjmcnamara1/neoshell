import QtQuick
import QtTest
import "../../shell/services/notifs.js" as N

TestCase {
    name: "Notifs"

    function fake(id, app, extra) {
        return Object.assign({
            id: id,
            appName: app,
            appIcon: "",
            summary: "s" + id,
            body: "b" + id,
            urgency: 1,
            actions: []
        }, extra || {});
    }

    function rec(id, app, time) {
        return N.record(fake(id, app), time);
    }

    function test_record() {
        const r = N.record(fake(7, "", {
            urgency: 2,
            body: "hi <img src=\"http://x/y.png\"/> <b>there</b>",
            actions: [
                {
                    identifier: "default",
                    text: "Open"
                },
                {
                    identifier: "reply",
                    text: ""
                }
            ]
        }), 1000);
        compare(r.key, "1000-7");
        compare(r.app, "unknown");
        compare(r.urgency, "critical");
        compare(r.body, "hi  <b>there</b>");
        compare(r.actions, [
            {
                id: "default",
                label: "Open"
            },
            {
                id: "reply",
                label: "reply"
            }
        ]);
        compare(N.defaultAction(r), "default");
        compare(N.buttons(r).map(a => a.id), ["reply"]);
        compare(N.urgencyName(0), "low");
        compare(N.urgencyName(9), "normal");
    }

    function test_addCapsNewestFirst() {
        let l = [];
        for (let i = 0; i < 5; i++)
            l = N.add(l, rec(i, "a", 100 + i), 3);
        compare(l.map(r => r.id), [4, 3, 2]);
        l = N.add(l, l[2], 3); // re-adding the same key moves it, no duplicate
        compare(l.map(r => r.id), [2, 4, 3]);
        compare(N.add(l, rec(9, "a", 1), 0), []);
    }

    function test_removeAndOrdered() {
        const l = [rec(1, "a", 10), rec(2, "b", 20), rec(3, "a", 30), rec(4, "c", 5)];
        compare(N.ordered(l).map(r => r.id), [3, 2, 1, 4]);
        const runs = N.ordered([rec(1, "a", 10), rec(2, "a", 20), rec(3, "b", 15), rec(4, "a", 30)]);
        compare(runs.map(r => r.id), [4, 2, 3, 1]);
        compare([0, 1, 2, 3].map(i => N.runLength(runs, i)), [2, 1, 1, 1]);
        compare(N.runLength(runs, 9), 0);
        compare(N.remove(l, "20-2").map(r => r.id), [1, 3, 4]);
        compare(N.removeApp(l, "a").map(r => r.id), [2, 4]);
    }

    function test_roundTrip() {
        const l = [rec(1, "a", 10), N.record(fake(2, "b", {
                actions: [
                    {
                        identifier: "x",
                        text: "X"
                    }
                ]
            }), 20)];
        const back = N.parse(N.serialize(l), 200);
        compare(back.map(r => r.key), ["20-2", "10-1"]);
        compare(back[0].actions, [
            {
                id: "x",
                label: "X"
            }
        ]);
        compare(N.parse(N.serialize(l), 1).length, 1);
    }

    function test_parseTolerant() {
        compare(N.parse("", 10), []);
        compare(N.parse("{not json", 10), []);
        compare(N.parse("[1,2]", 10), []);
        const t = JSON.stringify({
            history: [null,
                {
                    key: "k",
                    app: "a",
                    time: 1,
                    urgency: "weird",
                    actions: [
                        {
                            id: 3
                        },
                        {
                            id: "ok"
                        }
                    ],
                    body: "<img src=x>y"
                },
                {
                    key: 5,
                    app: "a",
                    time: 1
                }
            ]
        });
        const r = N.parse(t, 10);
        compare(r.length, 1);
        compare(r[0].urgency, "normal");
        compare(r[0].body, "y");
        compare(r[0].actions, [
            {
                id: "ok",
                label: "ok"
            }
        ]);
    }

    function test_timeoutPolicy() {
        const cfg = {
            normal: 5000,
            low: 4000
        };
        compare(N.timeoutFor(1, -1, cfg), 5000);
        compare(N.timeoutFor(0, -1, cfg), 4000);
        compare(N.timeoutFor(1, 0, cfg), 5000);
        compare(N.timeoutFor(1, 1500, cfg), 1500);
        compare(N.timeoutFor(2, 1500, cfg), 0);
        compare(N.timeoutFor("critical", -1, cfg), 0);
    }

    function test_tick() {
        const p = [
            {
                key: "a",
                left: 300
            },
            {
                key: "b",
                left: 0
            },
            {
                key: "c",
                left: 100
            }
        ];
        let r = N.tick(p, 250, true);
        compare(r.left, p);
        compare(r.expired, []);
        r = N.tick(p, 250, false);
        compare(r.left, [
            {
                key: "a",
                left: 50
            },
            {
                key: "b",
                left: 0
            }
        ]);
        compare(r.expired, ["c"]);
    }

    function test_dnd() {
        verify(N.shouldPopup(1, false));
        verify(!N.shouldPopup(1, true));
        verify(!N.shouldPopup(0, true));
        verify(N.shouldPopup(2, true));
    }

    function test_misc() {
        compare(N.clamp(5, 3), 2);
        compare(N.clamp(-1, 3), 0);
        compare(N.clamp(2, 0), 0);
        compare(N.ago(0, 30000), "now");
        compare(N.ago(0, 120000), "2m");
        compare(N.ago(0, 7200000), "2h");
        compare(N.ago(0, 2 * 86400000), "2d");
    }
}
