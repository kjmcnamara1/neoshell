# Window info popup — plan

Spec: `docs/superpowers/specs/2026-12-05-windowinfo-design.md`.

Note: the working tree has unrelated uncommitted edits (incl.
`defaults.toml`, `docs/config.md`); don't commit — leave for the owner.

## Task 1 — pure logic `shell/modules/windowinfo/windowinfo.js` (TDD)

Test `tests/qml/tst_windowinfo.qml` first, then implement:

- `parseProc(text) -> {exe, cmd, cwd}`: three lines (readlink exe, cmdline
  with NUL→space, readlink cwd); missing lines → "".
- `rows(win, workspaces, proc) -> [{label, value}]`: `[]` for null win.
  Labels: Title, App ID, Window ID, PID, Workspace (`idx · name (id N)` /
  `idx (id N)`), Output, Floating, Focused, Urgent (yes/no), Position
  (`column C, tile T` or `floating`), Tile size, Window size (`W × H`,
  rounded), Offset in tile, Tile position (only when non-null), Executable,
  Command, Working dir (proc rows omitted when empty). Rows whose niri value
  is absent are omitted.
- `asText(rows) -> string`: `label: value` lines, labels padded to the longest.
  Run: `mise run test`.

## Task 2 — `shell/modules/windowinfo/WindowInfo.qml`

- Scope with `open`, `win`, `proc`, `busy`; `IpcHandler` target `windowinfo`:
  `focused()`, `pick()`, `toggle()`, `close()`.
- `Process` running `niri msg -j focused-window` / `pick-window`
  (StdioCollector); the popup is closed while picking; null result → reopen
  previous or stay closed. Second `Process` reads `/proc/<pid>` via sh.
- GlassWindow + VimNavCore, tables normal = keys.normal + keys.windowinfo;
  actions down/up/first/last/half_*, yank (value), yank_all, pick, refresh,
  help; ListView of label/value rows; KeyHints.
- `qmldir` if other modules have one; load from `shell.qml` behind
  `modules.windowinfo.enabled` (default true).

## Task 3 — config + docs

- `defaults.toml`: `[modules.windowinfo] enabled = true` with comment;
  `[keys.windowinfo] yank_all = ["Y"], pick = ["p"], refresh = ["r"]`.
- `mise run gen:config-docs`; `docs/cli.md` section `### windowinfo`.
  Run: `mise run test` + `mise run lint` (or what exists).

## Task 4 — niri binds (`~/.config/niri/binds.kdl`)

`Mod+Shift+Y` → `nsh windowinfo toggle`; `Mod+Alt+Y` → `nsh windowinfo pick`
(check `Mod+Alt+Y` free). `niri validate`.

## Task 5 — verify

`mise run nested`, open both, screenshot check. Then live shell reload.
