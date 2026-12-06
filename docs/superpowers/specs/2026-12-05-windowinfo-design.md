# Window info popup — design (short)

Approved by the owner 2026-12-05.

## Intent

Replace `~/.config/niri/scripts/active-window-info` (niri `pick-window` →
temp file → nvim in a terminal) with a neoshell popup. Usually the owner
wants the focused window; occasionally they want to click one.

## Goals

- Popup listing every field niri reports for a window plus process info.
- Default target: the focused window. Mouse pick on demand.
- `nsh windowinfo …` IPC and niri keybinds.

## Non-goals

- Editing/acting on the window (kill, move…). Live updating while open.

## Approaches

1. **neoshell module (picked)**: GlassWindow + VimNav like `Demo.qml`; data
   from `niri msg -j focused-window` / `niri msg -j pick-window`, workspace
   and output from the `Niri` service, process info from `/proc/<pid>`.
2. Keep the script, pipe JSON to a terminal pager: no glass, no copy keys,
   doesn't fit neoshell.
3. Notification with the info: too little room, no copying.

## Design

- `shell/modules/windowinfo/WindowInfo.qml` + pure `windowinfo.js`
  (`rows(win, ws, proc)` → `[{label, value}]`, `asText(rows)`), loaded from
  `shell.qml` behind `[modules.windowinfo] enabled = true`.
- Rows: id, title, app id, pid, workspace (idx + name, id), output, floating,
  focused, urgent, column/tile, tile size, window size, offset in tile,
  tile position (when niri gives one), exe, command line, cwd.
- Keys: `[keys.normal]` (j/k, g/G, y copies the selected value, Esc/q close,
  ? help) plus `[keys.windowinfo]`: `Y` copy all as text, `p` pick with the
  mouse, `r` refresh (re-read the same window, or the focused one).
- Picking: popup hides while `niri msg pick-window` runs (so the click hits
  a real window), reopens with the result; cancelled pick reopens the
  previous window, or closes if there was none.
- IPC target `windowinfo`: `focused`, `pick`, `toggle` (focused), `close`.
- niri binds (`~/.config/niri/binds.kdl`): `Mod+Shift+Y` → `nsh windowinfo
toggle`; `Mod+Alt+Y` → `nsh windowinfo pick`. Script file left in place.
- Docs: `docs/cli.md`, `defaults.toml` + `mise run gen:config-docs`.
- Tests: `tests/qml/tst_windowinfo.qml` for `windowinfo.js`; visual check in
  `mise run nested` only (Exclusive keyboard).

## Builder's calls

Layout details, row wording, `/proc` read method (FileView/Process).
