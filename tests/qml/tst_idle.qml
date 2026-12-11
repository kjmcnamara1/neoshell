import QtQuick
import QtTest
import "../../shell/services/idle.js" as I

TestCase {
    name: "Idle"

    readonly property var stasis: I.schedule({
        dim: 30,
        lock: 300,
        dpms: 300,
        suspend: 1200
    })

    function test_scheduleStasisDefaults() {
        compare(stasis, [
            {
                name: "dim",
                at: 270
            },
            {
                name: "lock",
                at: 300
            },
            {
                name: "dpms",
                at: 600
            },
            {
                name: "suspend",
                at: 1800
            }
        ]);
    }

    function test_scheduleSkipsZero() {
        const s = I.schedule({
            dim: 10,
            lock: 0,
            dpms: 60,
            suspend: 0
        });
        compare(s.map(x => x.name + x.at), ["dim50", "dpms60"]);
        compare(I.schedule({}), []);
        // dim alone does nothing; a dim longer than the stage starts at 1 s
        compare(I.schedule({
            dim: 30
        }), []);
        compare(I.schedule({
            dim: 99,
            lock: 20
        })[0].at, 1);
        compare(I.schedule({
            lock: "bad",
            dpms: -5,
            suspend: 2.6
        }), [
            {
                name: "suspend",
                at: 3
            }
        ]);
    }

    function test_current() {
        compare(I.current(stasis, [false, false, false, false]), -1);
        compare(I.current(stasis, [true, false, false, false]), 0);
        compare(I.current(stasis, [true, true, true, false]), 2);
    }

    function test_actionsForward() {
        compare(I.actions(stasis, -1, 0), ["dim"]);
        compare(I.actions(stasis, 0, 1), ["lock", "undim"]);
        // a jump (e.g. monitors re-enabled late) still locks before dpms
        compare(I.actions(stasis, -1, 2), ["dim", "lock", "dpms", "undim"]);
        compare(I.actions(stasis, 1, 2), ["dpms"]);
        compare(I.actions(stasis, 2, 3), ["suspend"]);
    }

    function test_actionsResume() {
        compare(I.actions(stasis, 0, -1), ["undim"]);
        // locked stays locked; nothing to undo
        compare(I.actions(stasis, 1, -1), []);
        compare(I.actions(stasis, -1, -1), []);
        // screens were powered off: power them back on (umbriel needs it)
        compare(I.actions(stasis, 2, -1), ["wake"]);
        compare(I.actions(stasis, 3, -1), ["wake"]);
    }

    function test_inhibitReason() {
        const base = {
            manual: false,
            inhibitMedia: true,
            playing: false,
            apps: ["^gamescope$", "^steam_app_.*", "^ELDEN RING$", "(bad"],
            windows: [
                {
                    app_id: "brave",
                    title: "x"
                }
            ]
        };
        compare(I.inhibitReason(base), "");
        compare(I.inhibitReason(Object.assign({}, base, {
            manual: true
        })), "manual");
        compare(I.inhibitReason(Object.assign({}, base, {
            playing: true
        })), "media");
        compare(I.inhibitReason(Object.assign({}, base, {
            playing: true,
            inhibitMedia: false
        })), "");
        compare(I.inhibitReason(Object.assign({}, base, {
            windows: [
                {
                    app_id: "steam_app_1245620",
                    title: "ELDEN RING"
                }
            ]
        })), "app steam_app_1245620");
        compare(I.inhibitReason(Object.assign({}, base, {
            windows: [
                {
                    app_id: "",
                    title: "ELDEN RING"
                }
            ]
        })), "app ELDEN RING");
        // Proton under XWayland (umbriel): exe as app_id, ™ in the title.
        const proton = Object.assign({}, base, {
            apps: ["^eldenring\\.exe$", "^ELDEN RING"],
            windows: [
                {
                    app_id: "eldenring.exe",
                    title: "ELDEN RING™"
                }
            ]
        });
        compare(I.inhibitReason(proton), "app eldenring.exe");
        proton.windows[0].app_id = "";
        compare(I.inhibitReason(proton), "app ELDEN RING™");
    }

    function test_status() {
        compare(I.status(stasis, -1, "", false), "disabled ([modules.idle] enabled = false)");
        compare(I.status(stasis, 1, "", true), "stage lock; dim@270s lock@300s dpms@600s suspend@1800s");
        compare(I.status([], -1, "media", true), "inhibited (media); no stages");
    }
}
