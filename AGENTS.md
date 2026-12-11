# neoshell

Quickshell (QML) desktop shell for **niri**, replacing Dux Modular Shell (DMS, `dux-shell`) module by module. CLI: `nsh <target> <fn> [args]`.
Scope and decisions: `docs/superpowers/specs/2026-12-03-neoshell-design.md`. §1 decisions are settled; §12 amendments (no dashboard, no bar focus, new bar layout) override earlier sections. Milestone plans: `docs/superpowers/plans/`.
Targets niri 26.04, quickshell 0.3.2, Qt 6.12 (Arch). Built: M0–M15 (cutover done; lock/idle/polkit/notifications/clipboard/wallpaper still default off for other users). The owner runs the AUR package (`neoshell`, `/usr/share/neoshell`); this checkout is for development.

## Workflow (mise is the only task runner)

- `mise trust && mise install` once (it also points `core.hooksPath` at `dev/git-hooks`); `mise tasks` lists tasks. New tools and tasks go in `mise.toml`, never pacman/pip/Makefile.
- `mise run check` (lint + typecheck + test + niri validation) must be green before calling anything done.
- Python types: `mise run typecheck` runs basedpyright and `ty` over `tests` and the extensionless `helpers/nsh-*`. Both tools skip files without a `.py` suffix, so the task names them explicitly; running `basedpyright` or `ty check` yourself from the repo root misses every helper. `pyrightconfig.json` turns off the rules that do not fit this codebase: `reportExplicitAny`/`reportAny` (TOML, sqlite and JSON data are `Any`), `reportUnusedCallResult`, and `reportUninitializedInstanceVariable` (unittest classes fill attributes in `setUp`).
- Commits are [Conventional Commits](https://www.conventionalcommits.org) (`feat(scope): …`, `fix: …`; types in `dev/git-hooks/commit-msg`, which rejects anything else). Merge commits keep git's default message.
- User-visible changes get a line under `## [Unreleased]` in `CHANGELOG.md` (Keep a Changelog: Added / Changed / Fixed / Removed) in the same commit. `mise run release` refuses an empty `[Unreleased]` and uses it as the release notes.
- Tests: python `tests/test_*.py` (unittest; one file: `python3 -m unittest tests.test_nsh_config` from the repo root), CLI `tests/test_*.sh`, QML `tests/qml/tst_*.qml` (qmltestrunner, offscreen). One QML file: `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/qml/tst_vimnav.qml`.
- QML lint is `dev/qml-lint`: it rebuilds quickshell's `qs.*` module tree in a private temp dir, because plain qmllint can't resolve `import qs.…`.
- qmllint misses some load errors (e.g. a method named `escape` is illegal, inline `component X:` types used in the same file fail at runtime), so after QML changes start the shell (`qs -p "$QS_CONFIG_PATH" -d`) and check `mise run logs` for `ERROR`, then `mise run stop`.
- `mise run run` / `stop` / `logs` manage the dev instance in the live session. The shell always runs by real path (`qs -p <repo>/shell/shell.qml`; mise sets `QS_CONFIG_PATH`), never through a `~/.config/quickshell` symlink, because quickshell keeps symlinked paths and `Paths.helpersDir` then breaks.

## Testing in the owner's live session

- The owner is working in this session. A surface with `WlrKeyboardFocus.Exclusive` steals their keyboard, so never open one there. Test key handling with qmltestrunner `keyClick`, and anything visual or interactive in `mise run nested`.
- Lock/idle/polkit only in `mise run nested`: a quickshell crash while locked leaves the real session locked.
  - `mise run nested:auth` (dev/niri-auth.kdl, dev/config-auth: lock + idle on, timeouts in seconds, `NEOSHELL_AUTH_MOCK=1`: password `test`, dpms/suspend/power only logged). Real PAM without root: `NEOSHELL_PAM_DIR=dev/pam` + `[lock] pamConfig = "neoshell-unix"` (pam_unix checks your own password).
  - Every IPC call that can lock goes through `dev/nested-ipc <nested-niri-pid> <qs-pid> …`: it refuses unless that niri runs a repo dev/*.kdl nested in the live display and serves the qs instance's socket.
  - Editing QML while the nested lock is up hot-reloads the lock away: qs exits and niri keeps the dead lock. Unlock first. On restart `[lock] relockOnStart` locks again (that is the crash-recovery path).
  - Fake logind: `NEOSHELL_LOGIND_FAKE=<fifo>` and write gdbus-shaped lines (`/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (true,)`). Never trigger real sleep.
  - Polkit: `NEOSHELL_POLKIT_MOCK=1` (or `NEOSHELL_AUTH_MOCK=1`) never creates a `PolkitAgent`; `polkit mock` opens a fake request. A nested qs shares the system bus, so a real agent there would register for the live session.
  - Greeter: `mise run greeter:mock`. `greeter/install.sh` needs root and the owner's OK (`--dry-run` is safe).
  - Never feed `/dev/zero` (or any endless stream) to something that reads to EOF: one test did and OOM-killed the owner's browser.
- Non-interactive checks go through IPC: `nsh shell configGet glass.alpha`, `nsh shell themeGet name`, `nsh shell configError`.
- `qs list --all` shows DMS's quickshell too. Only ever kill neoshell with `mise run stop` or `qs -p <path> kill`.
- quickshell logs a Qt 6.12.0-vs-6.12.1 build mismatch warning. It's harmless unless crashes appear (then rebuild quickshell).

## Gotchas

- Packaging: `packaging/aur/neoshell/PKGBUILD` copies the tree to `/usr/share/neoshell` (with `/usr/bin/nsh` and `packaging/neoshell.service`). Release with `mise run release x.y.z`. The tag's GitHub release runs `.github/workflows/aur.yml`, which pushes the PKGBUILD to the AUR. A new runtime binary goes in `deps_table` (`bin/nsh`, which `nsh doctor` reads) and in the PKGBUILD's depends/optdepends (`tests/test_packaging.py` checks they match). Only packages whose absence breaks the shell are `depends`.
- The owner's session runs the packaged shell (`dev.mise.neoshell.service`, from their mise dotfiles). `mise run run` from this checkout starts a second instance, so stop the service first and start it again afterwards — or use `mise run live:dev` / `mise run live:system` to swap the two.
- New or changed IPC functions and `nsh` subcommands go in `docs/cli.md` (`tests/test_docs_cli.py` checks every IPC function is there).
- `IpcHandler` functions need typed args **and** return type (`string int bool real color void`), or they silently don't register. Check with `nsh ipc show`.
- Calling qs directly, put `--` before the target (`qs -p … ipc call -- osd show …`), or a function named `show` is parsed as `ipc show`. `bin/nsh` already does this.
- Singletons are created on first use, so one that owns an `IpcHandler` must be listed in `shell.qml`'s `services`, or its target never exists.
- qmllint can't resolve Quickshell's `margins.*`: add `// qmllint disable missing-property` on that line. Any `//` comment starting with `qmllint` is parsed as a directive.
- Singleton names must not collide with QtQuick types (`State` resolved to `QQuickState`, hence `ShellState`).
- `FileView { watchChanges }` only watches a file that exists at load; `Config.qml` polls while `config.toml` is missing. Reuse that pattern for any watched user file.
- Config is TOML-only: `~/.config/neoshell/config.toml` over `shell/config/defaults.toml` (every option is documented there; add new ones there, commented, then `mise run gen:config-docs` to regenerate `docs/config.md`; `tests/test_docs_config.py` fails while it is stale). `helpers/nsh-config` (python `tomllib`) merges, validates and emits JSON. The shell never writes `config.toml`, except `nsh-outputs` rewriting one `[outputs.profiles.<name>]` in place (switcher edit/rename/delete of a config profile; verified by re-parsing, `.bak` kept); runtime choices go through `ShellState` to `~/.local/state/neoshell/state.json`. `NEOSHELL_{CONFIG,STATE,CACHE}_DIR` override paths.
- Notifications (`[modules.notifications]`, off by default) take `org.freedesktop.Notifications` on whatever bus qs sees. Test them only on a private bus: run nested niri under `dbus-run-session`, have it `spawn-sh-at-startup "env > file"`, and start qs/`notify-send` with that file's `DBUS_SESSION_BUS_ADDRESS`/`WAYLAND_DISPLAY`/`NIRI_SOCKET` (refuse if the address is `/run/user/1000/bus`). Editing QML hot-reloads qs and drops live notifications (history stays).
- DMS (`dms.service`) is running. Notifications, polkit agent, session lock, tray watcher and clipboard watcher each allow one owner, so neoshell's copy stays disabled while DMS owns it.
- neoshell writes only `~/.config/niri/neoshell/*.kdl`, and validates with `niri validate` before moving into place (niri hot-reloads includes). `config.kdl` and `~/.config/niri/dms/*` belong to the owner/DMS.
- Layer namespaces are `neoshell:<module>`; niri rules match on them.
- niri applies no background effects to session-lock surfaces, and the greeter has no desktop behind it. Lock, greeter and overview backdrop draw `components/BlurredWallpaper`; every other surface is a `GlassWindow` (compositor blur via `BackgroundEffect.blurRegion`).
- niri won't focus an already-mapped layer surface that switches to `OnDemand`; surfaces that need keys map with `Exclusive` (bar popups are their own surface for this; the bar itself never takes the keyboard).
- `niri/layer-rules.kdl` (included by the owner's niri config) turns xray off for `neoshell:*`: glass blurs the windows behind it, not only the wallpaper.
- Quickshell's `ObjectModel.values` (`Pipewire.nodes`, `SystemTray.items`, …) works at runtime but qmllint can't see it: `// qmllint disable missing-property` on that line.
- Starting qs by hand for the nested session: set both `WAYLAND_DISPLAY` and `NIRI_SOCKET` to the nested ones, or the `Compositor` service reads (and acts on) the live session. `qs kill` stops one instance; check `qs -p … list`. Drive the bar there with `nsh bar popup <widget id>`. wtype into nested niri is unreliable (Qt reads its first key with the old keymap, e.g. `l` arrives as Escape). Nested screenshots are stale until the nested window repaints: grab twice.
- Nested niri (winit) stalls for new Wayland clients while the host monitors are DPMS-off (Mesa EGL swap waits for frame callbacks; IPC still answers). `mise run nested` sets `vblank_mode=0` for this. Screenshot nested with `WAYLAND_DISPLAY=<nested> grim`; `qs -p … list` (so `nsh`) only sees instances on the current `WAYLAND_DISPLAY`.
- Bar popups (`shell/modules/bar/widgets/*Popup.qml`) extend `BarPopup`: set `count`, use `current`, override `activate`/`adjust`/`key(name, count)`; `widget` arrives after creation (react in `onWidgetChanged`/bindings, not `Component.onCompleted`). Popup keys: `[keys.normal]` + `[keys.popup]`.
- The shell also runs on umbriel (1.0): `Compositor.umbriel` is true when `$NIRI_SOCKET` is unset. `umbriel.js` maps `umbriel subscribe` snapshots into niri.js's state shape (string ids, plus `rect`/`output`/`pid` per window); actions go through `umbriel msg`. `nsh-outputs` renders `[output."<id>"]` TOML to `~/.config/umbriel/neoshell/outputs.toml`, and switcher previews are `umbriel config set` overrides, unset when the preview ends. Umbriel has no pick-window (windowinfo `pick` shows the focused window).
- niri 26.04 window JSON has no position for tiled windows (`tile_pos_in_workspace_view` is null); the screenshot overlay derives tiles from sizes (`screenshot.js windowRects`) and captures by window id.
- System-touching widgets (network, Bluetooth, Tailscale, VPN) act on the owner's real machine even from the nested session: look, don't click.
- Launcher providers (`shell/modules/launcher/providers/*.js`) are pure: everything they touch comes through the `ctx` that `Launcher.qml` builds (see `registry.js`), so they're tested with a fake ctx in `tests/qml/tst_launcher.qml`. `focus-on-type-in-overview` is not in niri 26.04 (`niri/layer-rules.kdl` keeps it commented).
- `niri msg pick-color` is mouse-only; screenshot and colour picker share a frozen-frame overlay.
- Greeter code runs as user `greeter` from `/usr/share/neoshell`, so it uses only pacman binaries, never mise tools.
- The greeter runs in niri (`greeter/niri.kdl`) or umbriel (`greeter/umbriel.toml`), picked by `greeter/install.sh [niri|umbriel]` (default umbriel when installed). Keep the two configs in step, and quit through `Compositor.umbriel` (`GreetdAuth.quitArgv`). `mise run greeter:mock` uses niri.
- AI is Claude only in v1. `~/.claude/projects` is about 536 MB, so parse incrementally. `helpers/aiquotas/` is vendored MIT code: keep `LICENSE` + `VENDORED.md`, patch only the cache path.
- matugen 4.2 refuses a config without `[config]` and `[templates]` tables; `helpers/nsh-theme-wallpaper` passes a private empty one plus `--dry-run --source-color-index 0`, so it never reads the owner's matugen config or writes files. Generated theme: `<cache>/themes/wallpaper/theme.toml`.
- App templates (`templates/`, `helpers/nsh-theme-render`) only touch targets in `[theme] apply` (default empty). Verify with `[theme.targets]` pointing at a scratch dir, never the owner's ghostty/gtk/qt/niri files.
- qs hot-reload misses edits to `.pragma library` JS files: restart the instance. `niri msg output … position set` needs `--` before a negative x. Nested (winit) niri accepts but ignores `transform`.
- QML's JS ignores `localeCompare` options (no numeric sort); a ListView's `highlightRangeMode` does nothing without a `highlight` item. A visible ListView `highlight` needs `highlightResizeDuration: 0`, or it grows from 0 at the default 400 px/s.
- Root-touching steps (greeter install, `/etc/pam.d/neoshell`, `/etc/greetd/config.toml`) need the owner's explicit OK each time. Back up first.

## Conventions

- Surfaces: `GlassWindow` + `GlassPanel` for looks; `VimNav` for keys (text surfaces open in INSERT, `Esc` → NORMAL, `Esc`/`q` closes), with `ModeBadge` + `KeyHints` (hints come from the live key tables). `shell/modules/demo/Demo.qml` is the reference wiring.
- Animation durations go through `Theme.dur(ms)` (honours `theme.animations`).
- No compiled code. Helpers are bash or stdlib python3 named `nsh-*` and must pass shellcheck/ruff (scripts are found by shebang).
- Every markdown file is formatted with prettierd (`mise run fmt`; `gen-config-docs.py` pipes through it too).
