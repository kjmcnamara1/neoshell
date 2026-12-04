.pragma library

.import "apps.js" as Apps
.import "run.js" as Run
.import "calc.js" as Calc
.import "windows.js" as Windows
.import "files.js" as Files
.import "unicode.js" as Unicode
.import "keys.js" as Keys
.import "clipboard.js" as Clipboard
.import "colors.js" as Colors

// The launcher's provider table. Each provider:
//   name, prefix: [strings] ("" = default), hint (placeholder), debounce (ms, optional),
//   query(text, ctx) -> items, or null when it will call ctx.deliver(items) later,
//   activate(item, mods, ctx)   mods: {ctrl, paste}
//   actions(item, ctx) -> items  (optional: the `l` sub-list)
//   copyText(item) -> string     (optional: what `y` copies; default item.title)
//   remove(item, query, ctx), wipe(query, ctx) -> items|null  (optional: dd/x, X)
// Items: {id, title, subtitle, icon, glyph?, glyphColor?, thumb? (clipboard image), ...provider data}.
// ctx (built by Launcher.qml, faked in tests): apps, windows, unicode, binds,
//   colors (colour picker history), frecency, now, home, shell, terminal (argv prefix), deliver(items),
//   run(key, argv, onStdout) (supersedes the previous run with that key),
//   exec(argv), copy(text), launched(id), focusWindow(id), clip (nsh-clip argv or null).
const list = [Apps.provider, Run.provider, Calc.provider, Windows.provider, Files.provider, Unicode.provider, Keys.provider, Clipboard.provider, Colors.provider];
