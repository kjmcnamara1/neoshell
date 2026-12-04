import QtQuick
import QtTest
import "../../shell/modules/bar/barnav.js" as B

TestCase {
    name: "BarNav"

    // workspaces(popup) · title · clock · audio(popup)
    readonly property var ctx: ({
            popups: [true, false, false, true],
            items: 0
        })

    function withItems(n) {
        return {
            popups: ctx.popups,
            items: n
        };
    }

    // Feed a list of actions, return the last {state, effect}.
    function run(state, actions, c) {
        let r = {
            state: state,
            effect: null
        };
        for (const a of actions)
            r = B.step(r.state, a, c || ctx);
        return r;
    }

    function test_idleIgnoresKeys() {
        for (const a of ["left", "right", "down", "activate", "close"])
            compare(B.step(B.idle(), a, ctx), {
                state: B.idle(),
                effect: null
            });
    }

    function test_focusSelectsFirstWidget() {
        compare(B.focus(ctx), {
            mode: "bar",
            widget: 0
        });
        compare(B.focus({
            popups: []
        }), B.idle());
    }

    function test_hlMoveAndClampAcrossSections() {
        const s = B.focus(ctx);
        compare(run(s, ["left"]).state.widget, 0);
        compare(run(s, ["right", "right", "right"]).state.widget, 3);
        compare(run(s, ["right", "right", "right", "right"]).state.widget, 3);
        compare(run(s, ["last", "left"]).state.widget, 2);
        compare(run(s, ["last", "first"]).state.widget, 0);
    }

    function test_enterOrJOpensPopup() {
        const s = B.focus(ctx);
        for (const a of ["down", "activate"])
            compare(run(s, [a]).state, {
                mode: "popup",
                widget: 0,
                item: 0
            });
    }

    function test_enterOnWidgetWithoutPopupActivatesIt() {
        const r = run(B.focus(ctx), ["right", "activate"]);
        compare(r.state, {
            mode: "bar",
            widget: 1
        });
        compare(r.effect, {
            type: "activate",
            widget: 1
        });
        // j on such a widget does nothing
        compare(run(B.focus(ctx), ["right", "down"]), {
            state: {
                mode: "bar",
                widget: 1
            },
            effect: null
        });
    }

    function test_popupJkMovesAndClamps() {
        const c = withItems(3);
        const open = run(B.focus(c), ["last", "down"], c).state;
        compare(run(open, ["down", "down"], c).state.item, 2);
        compare(run(open, ["down", "down", "down"], c).state.item, 2);
        compare(run(open, ["down", "up", "up"], c).state.item, 0);
        compare(run(open, ["last"], c).state.item, 2);
        compare(run(open, ["last", "first"], c).state.item, 0);
    }

    function test_popupHlAdjustsSelectedItem() {
        const c = withItems(3);
        const open = run(B.focus(c), ["last", "down", "down"], c).state;
        compare(B.step(open, "left", c).effect, {
            type: "adjust",
            widget: 3,
            item: 1,
            delta: -1
        });
        compare(B.step(open, "right", c).effect.delta, 1);
        compare(B.step(open, "right", c).state, open);
    }

    function test_popupEnterActivatesItem() {
        const c = withItems(2);
        const r = run(B.focus(c), ["down", "down", "activate"], c);
        compare(r.effect, {
            type: "activate",
            widget: 0,
            item: 1
        });
        compare(r.state.mode, "popup");
    }

    function test_emptyPopupHasNoEffects() {
        const c = withItems(0);
        const open = run(B.focus(c), ["down"], c).state;
        for (const a of ["activate", "left", "right"])
            compare(B.step(open, a, c).effect, null);
        compare(B.step(open, "down", c).state.item, 0);
    }

    function test_escapeBacksOutThenReleases() {
        const c = withItems(2);
        const open = run(B.focus(c), ["last", "down"], c).state;
        const back = B.step(open, "close", c);
        compare(back.state, {
            mode: "bar",
            widget: 3
        });
        compare(B.step(back.state, "close", c).state, B.idle());
    }

    function test_mouseToggle() {
        const c = withItems(2);
        const open = B.toggle(B.idle(), 3, c);
        compare(open, {
            mode: "popup",
            widget: 3,
            item: 0
        });
        compare(B.toggle(open, 3, c), B.idle());
        compare(B.toggle(open, 0, c), {
            mode: "popup",
            widget: 0,
            item: 0
        });
        // no popup: state unchanged
        compare(B.toggle(B.idle(), 1, c), B.idle());
    }

    function test_normalizeAfterWidgetsOrItemsShrink() {
        const big = withItems(5);
        const open = run(B.focus(big), ["last", "down", "last"], big).state;
        compare(open, {
            mode: "popup",
            widget: 3,
            item: 4
        });
        // the popup list shrank to 2 items
        compare(B.normalize(open, withItems(2)), {
            mode: "popup",
            widget: 3,
            item: 1
        });
        // the selected widget disappeared (e.g. media hid): fall back to a bar selection
        compare(B.normalize(open, {
            popups: [true, false],
            items: 2
        }), {
            mode: "bar",
            widget: 1
        });
        compare(B.normalize(open, {
            popups: []
        }), B.idle());
    }
}
