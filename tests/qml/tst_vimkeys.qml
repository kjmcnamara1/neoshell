import QtQuick
import QtTest
import "../../shell/components/vimkeys.js" as VK

TestCase {
    name: "VimKeys"

    readonly property var normalTable: ({
            "down": ["j", "Down"],
            "up": ["k", "Up"],
            "first": ["g g", "Home"],
            "last": ["G", "End"],
            "half_down": ["Ctrl+d"],
            "prev_section": ["Shift+Tab"],
            "next_section": ["Tab"],
            "dismiss": ["x", "d d"],
            "help": ["?"],
            "activate": ["Return", "o"]
        })
    readonly property var insertTable: ({
            "normal": ["Escape"],
            "down": ["Ctrl+j", "Down"],
            "activate": ["Return"]
        })

    function ev(key, text, mods) {
        return {
            key: key,
            text: text || "",
            modifiers: mods || Qt.NoModifier
        };
    }
    function ch(c, mods) {
        // Printable key: Qt reports the upper-case letter as key code.
        return ev(c.toUpperCase().charCodeAt(0), c, mods);
    }
    function run(table, events, countEnabled) {
        const m = VK.compile(table);
        const st = VK.createState();
        let r = null;
        for (const e of events)
            r = VK.feed(m, st, e, countEnabled !== false);
        return r;
    }

    function test_single_key() {
        const r = run(normalTable, [ch("j")]);
        compare(r.action, "down");
        compare(r.count, 1);
        verify(r.consumed);
    }
    function test_carousel_shift_return_beats_plain_return() {
        // [keys.carousel] merged over [keys.normal], as Carousel.qml does.
        const t = Object.assign({}, normalTable, {
            activate: ["Return"],
            activate_alt: ["Shift+Return", "Ctrl+Return"],
            random: ["r"]
        });
        compare(run(t, [ev(Qt.Key_Return, "\r")]).action, "activate");
        compare(run(t, [ev(Qt.Key_Return, "\r", Qt.ShiftModifier)]).action, "activate_alt");
        compare(run(t, [ev(Qt.Key_Return, "\r", Qt.ControlModifier)]).action, "activate_alt");
        compare(run(t, [ch("r")]).action, "random");
    }
    function test_named_key() {
        compare(run(normalTable, [ev(Qt.Key_Down)]).action, "down");
    }
    function test_count_prefix() {
        const r = run(normalTable, [ch("5"), ch("j")]);
        compare(r.action, "down");
        compare(r.count, 5);
    }
    function test_multi_digit_count() {
        compare(run(normalTable, [ch("1"), ch("2"), ch("k")]).count, 12);
    }
    function test_zero_alone_is_not_count() {
        const r = run(normalTable, [ch("0")]);
        compare(r.action, null);
        verify(!r.consumed);
    }
    function test_sequence() {
        const m = VK.compile(normalTable);
        const st = VK.createState();
        const r1 = VK.feed(m, st, ch("g"), true);
        compare(r1.action, null);
        verify(r1.consumed, "prefix of a sequence is consumed");
        compare(VK.feed(m, st, ch("g"), true).action, "first");
    }
    function test_sequence_mismatch_resets() {
        const m = VK.compile(normalTable);
        const st = VK.createState();
        VK.feed(m, st, ch("g"), true);
        const r = VK.feed(m, st, ch("z"), true);
        compare(r.action, null);
        compare(st.pending.length, 0);
        compare(VK.feed(m, st, ch("j"), true).action, "down");
    }
    function test_mismatch_restarts_with_current_key() {
        // "d" pending, then "j": d d fails, but j alone is still a valid action.
        const m = VK.compile(normalTable);
        const st = VK.createState();
        VK.feed(m, st, ch("d"), true);
        compare(VK.feed(m, st, ch("j"), true).action, "down");
    }
    function test_shifted_printable_matches_text() {
        compare(run(normalTable, [ev(Qt.Key_G, "G", Qt.ShiftModifier)]).action, "last");
        compare(run(normalTable, [ev(Qt.Key_Question, "?", Qt.ShiftModifier)]).action, "help");
    }
    function test_ctrl_chord() {
        compare(run(normalTable, [ev(Qt.Key_D, "\x04", Qt.ControlModifier)]).action, "half_down");
    }
    function test_alt_upper_means_shift() {
        const t = {
            fine: ["Alt+h"],
            coarse: ["Alt+H"]
        };
        compare(run(t, [ev(Qt.Key_H, "h", Qt.AltModifier)]).action, "fine");
        compare(run(t, [ev(Qt.Key_H, "H", Qt.AltModifier | Qt.ShiftModifier)]).action, "coarse");
    }
    function test_plain_d_is_not_ctrl_d() {
        const r = run(normalTable, [ch("d")]);
        compare(r.action, null);
        verify(r.consumed, "d is a sequence prefix");
    }
    function test_backtab() {
        compare(run(normalTable, [ev(Qt.Key_Backtab, "", Qt.ShiftModifier)]).action, "prev_section");
        compare(run(normalTable, [ev(Qt.Key_Tab)]).action, "next_section");
    }
    function test_return_and_enter() {
        compare(run(normalTable, [ev(Qt.Key_Return, "\r")]).action, "activate");
        compare(run(normalTable, [ev(Qt.Key_Enter, "\r", Qt.KeypadModifier)]).action, "activate");
    }
    function test_insert_plain_letter_passes_through() {
        const r = run(insertTable, [ch("j")], false);
        compare(r.action, null);
        verify(!r.consumed);
    }
    function test_insert_digits_not_counts() {
        const r = run(insertTable, [ch("5")], false);
        verify(!r.consumed);
    }
    function test_insert_ctrl_j() {
        compare(run(insertTable, [ev(Qt.Key_J, "\n", Qt.ControlModifier)], false).action, "down");
    }
    function test_insert_escape() {
        compare(run(insertTable, [ev(Qt.Key_Escape, "\x1b")], false).action, "normal");
    }
    function test_modifier_only_key_ignored() {
        const r = run(normalTable, [ev(Qt.Key_Shift, "", Qt.ShiftModifier)]);
        compare(r.action, null);
        verify(!r.consumed);
    }
    function test_bad_spec_skipped_others_kept() {
        const m = VK.compile({
            "close": ["Esc", "Escape"],
            "down": ["Ctl+d", "j"]
        });
        compare(m.errors.length, 2);
        const st = VK.createState();
        compare(VK.feed(m, st, ev(Qt.Key_Escape, "\x1b"), true).action, "close");
        compare(VK.feed(m, st, ch("j"), true).action, "down");
    }
    function test_non_string_spec_is_error_not_throw() {
        const m = VK.compile({
            "down": [1, "j"]
        });
        compare(m.errors.length, 1);
        compare(m.bindings.length, 1);
    }
    function test_shift_printable_rejected() {
        compare(VK.compile({
            "last": ["Shift+g"]
        }).errors.length, 1);
    }
    function test_count_cleared_by_unbound_key() {
        const r = run(normalTable, [ch("5"), ch("z"), ch("j")]);
        compare(r.action, "down");
        compare(r.count, 1);
    }
    function test_hint() {
        compare(VK.hint(normalTable, "down"), "j/↓");
        compare(VK.hint(normalTable, "first"), "gg/Home");
        compare(VK.hint(normalTable, "half_down"), "C-d");
        compare(VK.hint(normalTable, "nope"), "");
    }
}
