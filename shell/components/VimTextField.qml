import QtQuick

// The text field of every text surface: a TextInput that feeds its keys to
// `nav` and handles the INSERT editing actions TextInput lacks (spec §7):
// delete_word (Ctrl+w) and delete_line (Ctrl+u), remappable in [keys.insert].
// No theme import so it stays testable under qmltestrunner; surfaces style it.
TextInput {
    id: root

    property VimNavCore nav: null

    // Readline Ctrl+w: spaces before the cursor, then the word before them.
    function deleteWordBack(): void {
        let i = cursorPosition;
        while (i > 0 && /\s/.test(text[i - 1]))
            i--;
        while (i > 0 && !/\s/.test(text[i - 1]))
            i--;
        remove(i, cursorPosition);
    }

    function deleteToStart(): void {
        remove(0, cursorPosition);
    }

    // Every key press, before nav sees it (AuthCard reads caps-lock from it).
    signal keyEvent(var event)

    Keys.onPressed: event => {
        root.keyEvent(event);
        if (root.nav)
            root.nav.handle(event);
    }

    Connections {
        target: root.nav

        function onAction(name: string, count: int): void {
            if (!root.activeFocus)
                return;
            for (let i = 0; i < Math.max(1, count); i++) {
                if (name === "delete_word")
                    root.deleteWordBack();
                else if (name === "delete_line")
                    root.deleteToStart();
            }
        }
    }
}
