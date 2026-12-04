import QtQuick
import QtTest
import "../../shell/components"

// VimTextField: Ctrl+w / Ctrl+u editing through the real key path (field ->
// VimNavCore -> action -> field), and plain typing untouched.
Item {
    width: 400
    height: 100

    VimNavCore {
        id: vimNav

        hasInput: true
        tables: ({
                normal: {
                    close: ["Escape", "q"]
                },
                insert: {
                    normal: ["Escape"],
                    delete_word: ["Ctrl+w"],
                    delete_line: ["Ctrl+u"]
                }
            })
    }

    VimTextField {
        id: field

        width: 300
        height: 30
        nav: vimNav
        focus: vimNav.mode === "insert"
    }

    TestCase {
        name: "VimTextField"
        when: windowShown

        function init() {
            vimNav.reset();
            field.text = "";
            field.forceActiveFocus();
        }

        function type(s) {
            for (const c of s)
                keyClick(c);
        }

        function test_typing() {
            type("ab c");
            compare(field.text, "ab c");
        }

        function test_ctrl_w_deletes_word_and_trailing_spaces() {
            field.text = "foo bar  ";
            field.cursorPosition = field.text.length;
            keyClick(Qt.Key_W, Qt.ControlModifier);
            compare(field.text, "foo ");
            keyClick(Qt.Key_W, Qt.ControlModifier);
            compare(field.text, "");
            keyClick(Qt.Key_W, Qt.ControlModifier);
            compare(field.text, "");
        }

        function test_ctrl_w_mid_text_keeps_the_rest() {
            field.text = "one two three";
            field.cursorPosition = 7;
            keyClick(Qt.Key_W, Qt.ControlModifier);
            compare(field.text, "one  three");
            compare(field.cursorPosition, 4);
        }

        function test_ctrl_u_deletes_to_start() {
            field.text = "hello world";
            field.cursorPosition = 6;
            keyClick(Qt.Key_U, Qt.ControlModifier);
            compare(field.text, "world");
            compare(field.cursorPosition, 0);
        }

        function test_escape_still_reaches_nav() {
            keyClick(Qt.Key_Escape);
            compare(vimNav.mode, "normal");
        }
    }
}
