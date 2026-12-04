# neoshell

Quickshell (QML) desktop shell for **niri**, intended to replace Dux Modular Shell (DMS, `dux-shell`) module by module. The CLI is `nsh`.
The source of truth for scope and decisions is `docs/superpowers/specs/2026-12-03-neoshell-design.md`. Read it before adding features, and don't re-open the decisions listed in §1.

Status: design drafted and awaiting owner approval; no implementation yet. Targets niri 26.04 and quickshell 0.3.2 (Arch).

## mise (the only task runner / tool manager)
- `mise.toml` owns dev tools (shellcheck, shfmt, ruff), user-space runtime binaries (cliphist, satty), env vars and all tasks. Don't add a Makefile/justfile, or install these tools with pacman or pip. New tools and tasks go in `mise.toml`.
- First time: `mise trust && mise install`. `mise tasks` lists tasks.
- Inside the repo, `[env]` sets `QS_CONFIG_NAME=neoshell`, so plain `qs ipc show` / `qs log` / `qs kill` target neoshell, and it puts `bin/` (with `nsh`) on PATH.
- mise tools are NOT on PATH outside the repo. The systemd unit runs `mise exec -C <repo> -- qs …`; niri binds call `<repo>/bin/nsh` by absolute path.
- The greeter runs as user `greeter` from `/usr/share/neoshell`, so greeter/lock/AuthCard code may only use pacman binaries, never mise ones.
- Can't come from mise (pacman): quickshell, niri, wlsunset (not installed yet), grim, slurp, wl-clipboard, wtype, qalc, fd, tesseract, zbar, sqlite3, curl.

## Run / check
- `mise run run`: symlinks `shell/` to `~/.config/quickshell/neoshell` and runs `qs -c neoshell -n`. Fails if `~/.config/quickshell/shell.qml` exists, because that makes quickshell ignore named configs.
- `mise run check` (= `lint` + `check:niri`) before declaring anything done. `mise run fmt` formats. qmllint and qmlformat come from `$QT_BIN` (`/usr/lib/qt6/bin`, not on PATH).
- `mise run nested`: shell inside a nested niri. Required for lock/idle/polkit testing, because a quickshell crash while locked leaves the real session locked.
- `mise run greeter:mock`: greeter in nested niri, with password `test`.
- `mise run logs` shows the log; `qs ipc show` lists registered IPC targets.
- Check generated niri KDL with `niri validate -c <file>` before moving it into place. niri hot-reloads includes, so a bad file breaks the live session config.

## Gotchas
- `IpcHandler` functions need explicit argument **and** return types (`string int bool real color void`), or they silently don't register. Every module has `target: "<module>"`, reached through `nsh <target> <fn>`.
- DMS (`dms.service`) is running. Notifications, the polkit agent, session lock, the tray watcher and the clipboard watcher can each have only one owner. Don't enable neoshell's copy while DMS still owns it.
- Never edit `~/.config/niri/config.kdl` or `~/.config/niri/dms/*` (DMS rewrites them). neoshell writes only `~/.config/niri/neoshell/*.kdl`; the owner switches the includes by hand.
- niri applies no background effects to session-lock surfaces, and the greeter has no desktop behind it. Lock and greeter fake the blur in QML (`GlassPanel { fakeBlur: true }`); everything else uses `BackgroundEffect.blurRegion`.
- Layer namespaces are `neoshell:<module>`, and niri rules match on them (`neoshell:backdrop` uses `place-within-backdrop`). Don't rename them.
- niri window JSON has no absolute screen geometry, and `niri msg pick-color` is mouse-only. Screenshot and colour picker share `components/FreezeOverlay` instead.
- AI is Claude only in v1. `~/.claude/projects` is about 536 MB, so parse incrementally (byte offsets cached).
- `helpers/aiquotas/` is vendored MIT code. Keep `LICENSE` and `VENDORED.md`, and patch only the cache path.
- Root-touching steps (`mise run install:greeter`, `/etc/pam.d/neoshell`, `/etc/greetd/config.toml`) need the owner's explicit OK each time. Back up first.

## Conventions
- All surface backgrounds go through `components/GlassPanel`; all keyboard handling goes through `components/VimNav` (vim modal: text surfaces open in INSERT, `Esc` → NORMAL, `Esc` again closes). Key-hint text is generated from the same binding table.
- No compiled code. Helpers in `helpers/` are bash or stdlib-only python3, prefixed `nsh-`, and run through `Process`.
- Every user option goes in `~/.config/neoshell/config.toml`, with defaults and docs in `shell/config/defaults.toml`. A new option means adding it there, commented. QML can't parse TOML, so `helpers/nsh-config` (python `tomllib`) merges, validates and emits JSON for the `Config` singleton.
- The shell never writes `config.toml`. Runtime choices (theme, wallpaper, DND, …) go to `~/.local/state/neoshell/state.json`. Cache: `~/.cache/neoshell/`.
- Themes: `themes/<name>/theme.toml` + `backgrounds/`; user themes in `~/.config/neoshell/themes/` override built-ins.
