import QtQuick
import QtTest
import "../../shell/components"

// Integration: VimNavCore wired the way every text surface wires it (TextInput
// in INSERT, key sink in NORMAL). Real key events through the focus chain.
Item {
    id: root

    width: 400
    height: 300

    VimNavCore {
        id: vimNav

        hasInput: true
        tables: ({
                normal: {
                    down: ["j", "Down"],
                    first: ["g g"],
                    insert: ["i", "/"],
                    close: ["Escape", "q"]
                },
                insert: {
                    normal: ["Escape"],
                    down: ["Ctrl+j"],
                    activate: ["Return"]
                }
            })
    }

    Item {
        id: sink

        focus: vimNav.mode === "normal"
        Keys.onPressed: event => vimNav.handle(event)
    }

    TextInput {
        id: field

        width: 200
        height: 30
        focus: vimNav.mode === "insert"
        Keys.onPressed: event => vimNav.handle(event)
    }

    SignalSpy {
        id: actions

        target: vimNav
        signalName: "action"
    }

    SignalSpy {
        id: closes

        target: vimNav
        signalName: "closeRequested"
    }

    TestCase {
        name: "VimNav"
        when: windowShown

        function init() {
            field.text = "";
            vimNav.reset();
            actions.clear();
            closes.clear();
        }

        function test_opens_in_insert_with_field_focused() {
            compare(vimNav.mode, "insert");
            verify(field.activeFocus);
        }

        function test_typing_reaches_field_including_hjkl_and_digits() {
            keyClick("h");
            keyClick("j");
            keyClick("5");
            keyClick("k");
            compare(field.text, "hj5k");
            compare(actions.count, 0);
        }

        function test_ctrl_j_moves_without_typing() {
            keyClick("a");
            keyClick(Qt.Key_J, Qt.ControlModifier);
            compare(field.text, "a");
            compare(actions.count, 1);
            compare(actions.signalArguments[0][0], "down");
        }

        function test_escape_goes_normal_then_j_navigates() {
            keyClick("x");
            keyClick(Qt.Key_Escape);
            compare(vimNav.mode, "normal");
            verify(sink.activeFocus);
            compare(closes.count, 0, "first Esc must not close");
            keyClick("j");
            compare(field.text, "x", "j in NORMAL must not type");
            compare(actions.signalArguments[0][0], "down");
        }

        function test_count_in_normal() {
            keyClick(Qt.Key_Escape);
            keyClick("5");
            keyClick("j");
            compare(actions.signalArguments[0][1], 5);
        }

        function test_counts_off_frees_digits_for_bindings() {
            vimNav.counts = false;
            vimNav.tables = Object.assign({}, vimNav.tables, {
                normal: Object.assign({}, vimNav.tables.normal, {
                    tab_2: ["2"]
                })
            });
            keyClick(Qt.Key_Escape);
            keyClick("2");
            keyClick("j");
            vimNav.counts = true;
            compare(actions.count, 2);
            compare(actions.signalArguments[0][0], "tab_2");
            compare(actions.signalArguments[1][1], 1);
        }

        function test_i_returns_to_insert_and_types() {
            keyClick(Qt.Key_Escape);
            keyClick("i");
            compare(vimNav.mode, "insert");
            verify(field.activeFocus);
            compare(field.text, "", "the i itself must not be typed");
            keyClick("o");
            compare(field.text, "o");
        }

        function test_escape_twice_closes() {
            keyClick(Qt.Key_Escape);
            keyClick(Qt.Key_Escape);
            compare(closes.count, 1);
        }

        function test_q_closes_in_normal_only() {
            keyClick("q");
            compare(closes.count, 0);
            compare(field.text, "q");
            keyClick(Qt.Key_Escape);
            keyClick("q");
            compare(closes.count, 1);
        }

        function test_unbound_key_in_normal_is_swallowed() {
            keyClick(Qt.Key_Escape);
            keyClick("z");
            compare(field.text, "");
            compare(actions.count, 0);
        }

        function test_without_input_starts_normal_and_i_is_ignored() {
            vimNav.hasInput = false;
            vimNav.reset();
            compare(vimNav.mode, "normal");
            keyClick("i");
            compare(vimNav.mode, "normal");
            vimNav.hasInput = true;
        }
    }
}
