# neoshell

Quickshell (QML) desktop shell for **niri**, intended to replace Dux Modular Shell (DMS, `dux-shell`) module by module.
The source of truth for scope and decisions is `docs/superpowers/specs/2026-12-03-neoshell-design.md`. Read it before adding features, and don't re-open the decisions listed in §1.

Status: design drafted and awaiting owner approval; no implementation yet. Targets niri 26.04 and quickshell 0.3.2 (Arch).

## Run / check
- Dev link (once): `ln -s "$PWD/shell" ~/.config/quickshell/neoshell`. Then `qs -c neoshell -n`. `~/.config/quickshell/shell.qml` must NOT exist, or named configs are ignored.
- Greeter entrypoint runs by file path: `NEOSHELL_GREETER_MOCK=1 qs -p shell/greeter.qml`.
- `qs ipc show` lists registered IPC targets. `qs log -t 100` shows logs. `qs list` / `qs kill`.
- Lint/format are not on PATH: `/usr/lib/qt6/bin/qmllint`, `/usr/lib/qt6/bin/qmlformat`.
- Check any generated niri KDL with `niri validate -c <file>` before moving it into place. niri hot-reloads includes, so a bad file breaks the live session config.

## Gotchas
- `IpcHandler` functions need explicit argument **and** return types (`string int bool real color void`), or they silently don't register. Every module has `target: "<module>"`, reached through `neo <target> <fn>`.
- DMS (`dms.service`) is running. Notifications, the polkit agent, session lock and the tray watcher can each have only one owner. Don't enable neoshell's copy while DMS still owns it.
- Never edit `~/.config/niri/config.kdl` or `~/.config/niri/dms/*` (DMS rewrites them). neoshell writes only `~/.config/niri/neoshell/*.kdl`; the owner switches the includes by hand.
- niri applies no background effects to session-lock surfaces, and the greeter has no desktop behind it. Lock and greeter fake the blur in QML (`GlassPanel { fakeBlur: true }`); everything else uses `BackgroundEffect.blurRegion`.
- Layer namespaces are `neoshell:<module>`, and niri rules match on them (`neoshell:backdrop` uses `place-within-backdrop`). Don't rename them.
- niri window JSON has no absolute screen geometry, so don't build features that need it.
- Test lock/idle only in a nested niri, never in the live session: a quickshell crash while locked leaves the real session locked.
- Missing system deps: `wlsunset` (required for gamma), `satty`, `brightnessctl` (optional). `magick` exists only through mise, so it is not available to system or greeter code.
- Root-touching steps (`greeter/install.sh`, `/etc/pam.d/neoshell`, `/etc/greetd/config.toml`) need the owner's explicit OK each time. Back up first.

## Conventions
- All surface backgrounds go through `components/GlassPanel`; all keyboard handling goes through `components/VimNav` (vim modal: text surfaces open in INSERT, `Esc` → NORMAL, `Esc` again closes). Key-hint text is generated from the same binding table.
- No compiled code. Helpers in `helpers/` are bash or stdlib-only python3, run through `Process`.
- Config: `~/.config/neoshell/config.json` (live-reloaded through `JsonAdapter`). State: `~/.local/state/neoshell/`. Themes: `themes/<name>/theme.json` + `backgrounds/`; user themes in `~/.config/neoshell/themes/` override built-ins.
