# neoshell — design & implementation handoff

Status: **draft, awaiting owner approval** · Target: niri 26.04, quickshell 0.3.2 (Arch)

A Quickshell desktop shell for niri in the spirit of Omarchy: a thin top bar,
a spotlight launcher, frosted-glass surfaces everywhere, every element callable
from the command line, every element fully keyboard-driven with vim keys. It
replaces Dux Modular Shell (DMS, `dux-shell` 2.1.2), which the owner runs today,
piece by piece.

## 1. Decisions already made (do not re-litigate)

| Topic             | Decision                                                                                                                                                                      |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Name              | Project / quickshell config / greeter: **neoshell**. CLI: **`nsh`**.                                                                                                          |
| Migration         | **Feature-by-feature swap.** Every module has an `enabled` flag; DMS keeps running and hands over one module at a time. Greeter swaps last.                                   |
| Theming           | **Omarchy-style named themes** (palette + matching wallpapers) **plus optional "from wallpaper" mode via matugen**. Themes also re-skin external apps through templates.      |
| Keys              | **Vim modal.** Text surfaces open in INSERT; `Esc` → NORMAL (hjkl etc.); `Esc` in NORMAL closes. Surfaces without text input are always NORMAL.                               |
| Code              | **QML/JS + small shell/Python helpers** called through `Process`. No compiled daemon.                                                                                         |
| Bar               | **Full-width frosted strip on the top edge** (Omarchy-like).                                                                                                                  |
| Auth              | **Password only in v1**; auth component designed so fprintd can be added later.                                                                                               |
| Tooling           | **mise** (`mise.toml` at the repo root) owns dev tools, user-space runtime binaries, env vars and tasks. System libraries and anything the greeter needs stay as pacman deps. |
| Extra v1 features | **Clipboard history** (cliphist from mise), **colour picker**, **dashboard** (calendar, clock, weather, notifications, media), **AI quotas + local usage stats**.             |
| AI quotas         | **Vendor** the MIT `dms-ai-quotas` fetch scripts (agneswd) with their licence; write our own QML. Stats also include local token/cost totals.                                 |
| Config            | **One TOML file**, `~/.config/neoshell/config.toml`, for every option (§3.2). Themes are TOML too. The shell never writes it; runtime choices go to state.                    |
| AI scope (v1)     | **Claude only**: Claude quota provider + Claude Code local stats. Other providers/OpenCode later.                                                                             |
| Location          | **IP geolocation** on start, cached, with a config override (`location.lat/long`) that wins when set. Shared by weather and auto gamma.                                       |

## 2. Environment facts the design relies on (verified 2026-12-03)

- niri 26.04 has native background effects. Blur comes either from niri
  `layer-rule { background-effect { blur true } }` or from the client through
  `ext-background-effect`, which quickshell exposes as the attached
  `BackgroundEffect.blurRegion` (a `Region` with `radius`). Client-side regions follow
  rounded shapes exactly, so **use `BackgroundEffect`** and keep niri layer rules as a
  fallback.
- niri **does not** apply background effects to **session-lock surfaces**. The
  lockscreen (and the greeter, which has no desktop behind it) must draw their own
  blur in QML (`MultiEffect` over the wallpaper image).
- niri layer-rule `place-within-backdrop true` puts a layer surface into the
  overview backdrop. This is how the "overview blurred background" works (DMS does
  the same with namespace `dms:blurwallpaper`).
- niri layer-rule `focus-on-type-in-overview true` lets typing in the overview open
  the launcher.
- quickshell 0.3.2 modules in use: `Quickshell.Io` (`IpcHandler`, `Process`,
  `FileView`/`JsonAdapter`, `Socket`), `Quickshell.Wayland` (`WlrLayershell`,
  `WlSessionLock`, `IdleMonitor`, `IdleInhibitor`, `ScreencopyView`, `BackgroundEffect`,
  `Toplevel`), `Services.{Notifications, Polkit, Pam, Greetd, Pipewire, Mpris, UPower,
SystemTray}`, `Quickshell.Networking`, `Quickshell.Bluetooth`.
- `qs -p <file.qml>` runs a single QML file as a config. One source tree can
  therefore have two entrypoints, `shell.qml` and `greeter.qml`, that share components.
- `IpcHandler` functions must declare argument **and return types**, or they are
  silently not registered. Allowed types: `string int bool real color void`, at most 10 args.
  Use `qs ipc show` to list them.
- niri IPC: `niri msg --json event-stream` emits `WorkspacesChanged`,
  `WindowsChanged`, `WindowFocusChanged`, `OverviewOpenedOrClosed`,
  `KeyboardLayoutsChanged`, `ConfigLoaded`, etc. Window JSON has `id app_id title
workspace_id is_focused is_floating is_urgent pid layout`, but **no absolute
  on-screen geometry**. Connect directly to `$NIRI_SOCKET` with `Socket`, or run
  the CLI under `Process` + `SplitParser`.
- `niri validate -c <file>` checks a config. niri hot-reloads its config and
  includes on change, so a bad generated include breaks the user's live config.
- Present on the machine: grim, slurp, wl-copy, wpctl, playerctl, nmcli,
  bluetoothctl, matugen 4.2, fd, rg, qalc, tesseract, zbarimg, jq, python3, gdbus,
  systemd-inhibit, ddcutil, fprintd. `qmllint`/`qmlformat` live at
  `/usr/lib/qt6/bin/` (not on PATH). `magick` comes only from mise, so system and greeter code must not depend on it.
- **Missing, must be added as pacman deps:** `wlsunset` (gamma, not available via
  mise). Optional: `brightnessctl` (laptop backlight).
- **Provided by the repo's `mise.toml`** (verified installing and running):
  `cliphist` 0.7.0, `satty` 0.23.0, `shellcheck`, `shfmt`, `ruff`. The cliphist
  release asset is a bare binary, so the entry needs `bin = "cliphist"`, or mise
  names the file `v0.7.0`. mise tools are on PATH only inside the repo or under
  `mise exec -C <repo>`, so the systemd unit must launch through it (§3.1).
- `niri msg pick-color` exists but is mouse-only. The keyboard colour picker
  reuses the screenshot freeze overlay instead (§8.14).
- AI stats sources: Claude Code logs `~/.claude/projects/*/*.jsonl` (about 536 MB,
  257 files; `message.usage` has `input_tokens output_tokens
cache_read_input_tokens cache_creation_input_tokens`, `message.model`,
  `timestamp`). Parse incrementally. (OpenCode's `opencode.db` `session_v2` has
  `tokens_*` columns: a later stats source, not v1.)
- The DMS AI Quotas plugin lives at `~/.config/DankMaterialShell/plugins/aiQuotas/`
  (`fetch-usage.sh` + `providers/*.sh`, MIT, prints one JSON object).
- hyprlock and stasis are configured but **not installed**. Lock and idle currently come
  from DMS. greetd runs `dms-greeter` under niri with `/etc/greetd/niri/config.kdl`,
  which includes `/etc/greetd/niri/dms.kdl` (outputs).
- The owner has 4 outputs (2× 4K@1.5 Dell, Acer 1080p, HDMI 1080p).
  `~/.config/niri/config.kdl` includes `dms/*.kdl`. Its `dms/binds.kdl` holds about 40
  `dms ipc call …` binds, which is the parity checklist for the CLI.
- Unicode/emoji data is **not** on the system, so it must be bundled (generated JSON).

## 3. Architecture

```
neoshell/
  shell/                 quickshell config root, always run by real path (no symlink, §3.1)
    shell.qml            user-session entrypoint  (qs -p <repo>/shell/shell.qml)
    greeter.qml          greeter entrypoint       (qs -p /usr/share/neoshell/greeter.qml)
    config/              Config singleton (runs helpers/nsh-config on config.toml), defaults.toml
    theme/               Theme singleton (tokens), ThemeLoader
    services/            singletons, no UI: Niri, Audio, Brightness, Notifs, Idle, Gamma,
                         Outputs, Wallpapers, Media, Network, Bt, Battery, Logind, Apps,
                         Location, Weather, Clipboard, AiUsage
    components/          GlassPanel, GlassPopup, VimList, VimGrid, VimTextField,
                         ModeBadge, KeyHints, AuthCard, Clock, Icon
    modules/             one dir per feature, each with an IpcHandler + enabled flag
      bar/ launcher/ notifications/ osd/ wallpaper/ backdrop/ lock/ idle/ polkit/
      screenshot/ outputs/ powermenu/ gamma/ cheatsheet/
      clipboard/ colorpicker/ dashboard/ ai/
    data/                generated, committed: unicode.json
  bin/nsh                CLI wrapper (bash); on PATH via mise [env]
  helpers/               python/bash helpers: theme render, unicode gen, logind watch,
                         greeter sync, screenshot post-processing, ai-stats, geolocate
    aiquotas/            vendored dms-ai-quotas scripts + LICENSE + VENDORED.md (upstream commit)
  dev/                   nested-niri configs for `mise run nested` / `greeter:mock`
  mise.toml              tools, env, tasks (the only task runner; no Makefile/justfile)
  niri/                  include templates (layer rules, binds) installed into
                         ~/.config/niri/neoshell/
  greeter/               greetd niri config template, pam file, install script
  themes/                built-in themes (each: theme.toml + backgrounds/)
  templates/             app templates (niri colors, ghostty, gtk css, …)
```

### 3.1 Process model

- **User session:** one quickshell instance, started by a systemd user unit
  `neoshell.service` (`PartOf=graphical-session.target`), the same way
  `dms.service` is set up today. `ExecStart=/usr/bin/mise exec -C <repo> -- qs -p
<repo>/shell/shell.qml -n`, so mise tools (cliphist, satty) and `[env]` are
  present. Always run by real path: quickshell keeps a symlinked config path as
  is, which breaks locating `helpers/` relative to `shell/`. `mise
run install:user` writes it with the absolute repo path. Modules with a
  single-owner service stay disabled while DMS owns it (see §6).
- **Greeter:** cannot use mise (it runs as user `greeter`, and the shell tree is copied
  to `/usr/share`). Greeter code may depend **only** on pacman packages. Lint
  rule: no `Process` in `modules/lock`, `components/AuthCard` or `greeter.qml`
  may call a mise-provided binary.
- **Greeter:** greetd → `niri -c /etc/greetd/neoshell/niri.kdl` → spawn-at-startup
  `qs -p /usr/share/neoshell/greeter.qml`. After `Greetd.launch(...)` succeeds,
  the greeter quits niri (`niri msg action quit --skip-confirmation`).

### 3.2 Config

- **Every user option lives in one file, `~/.config/neoshell/config.toml`.** No
  other config files and no JSON config. Defaults ship as `shell/config/defaults.toml`
  (fully commented, doubling as the reference), and the user file overrides it key
  by key (deep merge; arrays replace).
- QML has no TOML parser. `helpers/nsh-config` (python3 `tomllib`, stdlib) merges
  the defaults with the user file, validates against the defaults' types, and prints
  one JSON object (`{"ok":true,"config":{…}}` or `{"ok":false,"error":"file:line:
msg"}`). The `Config` singleton watches the file (`FileView { watchChanges: true
}`), re-runs the helper on change, and exposes the result as plain properties.
- **The shell never writes `toml`** (that would destroy the user's comments
  and ordering). Runtime choices made through IPC or the UI (current theme,
  wallpaper per output, DND, gamma mode override, idle inhibit, bar hidden) are
  **state**, written to `~/.local/state/neoshell/state.json`. State wins over config
  until reset with `nsh shell resetState`. `nsh config edit` opens the file in
  `$EDITOR`, and `nsh config check` runs the validator.
- Sections: `modules.<name>.enabled`, `location`, `bar`, `launcher`,
  `notifications`, `clipboard`, `osd`, `idle`, `gamma`, `screenshot`, `colorpicker`,
  `wallpaper`, `weather`, `ai`, `theme`, `outputs`, `keys`.
- Never crash on an invalid file: keep the last good config and notify with the
  `file:line` error.
- Other state in `~/.local/state/neoshell/`: notification history, launcher
  frecency, colour history, location cache.

### 3.3 IPC + CLI

- Each module owns `IpcHandler { target: "<module>" }`.
- `bin/nsh` maps `nsh <target> <fn> [args…]` to `qs -p <repo>/shell/shell.qml ipc call <target>
<fn> [args…]`. It also has a few subcommands that need no running shell (`nsh
theme render`, `nsh greeter sync`, `nsh doctor`, `nsh binds install`, `nsh
install user`).
- niri binds must call nsh by **absolute path** (`spawn "<repo>/bin/nsh" …`),
  because niri's spawn PATH has no mise env. `nsh binds install` writes the
  absolute path. Inside `nsh`, the IPC path needs only `qs`, which is a system binary.
- `nsh ipc show` prints all targets. Fish completions are generated from `qs ipc show`.
- **Required targets / functions (v1):**

| target          | functions                                                                                                                    |
| --------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `bar`           | `toggle()`, `show()`, `hide()`, `focus()` (keyboard-navigate widgets)                                                        |
| `launcher`      | `toggle()`, `open(query:string)`, `mode(name:string)` (apps, files, run, calc, windows, unicode, keys)                       |
| `notifications` | `toggleHistory()`, `focus()`, `dismissAll()`, `dnd(on:bool)`, `toggleDnd()`                                                  |
| `osd`           | `show(kind:string, value:real)`                                                                                              |
| `audio`         | `up(step:int)`, `down(step:int)`, `mute()`, `micMute()` (each also triggers the OSD)                                         |
| `brightness`    | `up(step:int)`, `down(step:int)`                                                                                             |
| `wallpaper`     | `toggleCarousel()`, `set(path:string)`, `setFor(output:string, path:string)`, `next()`, `random()`                           |
| `theme`         | `set(name:string)`, `fromWallpaper(on:bool)`, `list(): string`, `reload()`                                                   |
| `lock`          | `lock(): string` (refuses without the PAM file), `isLocked(): bool`                                                          |
| `idle`          | `inhibit(on:bool)`, `toggleInhibit()`, `status(): string`                                                                    |
| `polkit`        | `isOpen(): bool`, `state(): string`, `mock(): string` (only with `NEOSHELL_POLKIT_MOCK=1`)                                   |
| `gamma`         | `mode(m:string)` (auto, manual, off), `temp(k:int)`, `toggle()`                                                              |
| `outputs`       | `toggle()` (switcher UI), `apply(profile:string)`, `cycle()`, `save(name:string)`, `list(): string`                          |
| `screenshot`    | `region()`, `scroll()`, `window()`, `output()`, `all()`, `ocr()`, `qr()`                                                     |
| `powermenu`     | `toggle()`                                                                                                                   |
| `cheatsheet`    | `toggle()`                                                                                                                   |
| `clipboard`     | `toggle()`, `clear()`, `pause(on:bool)` (stop recording, e.g. while typing passwords)                                        |
| `colorpicker`   | `pick(format:string)` (hex, rgb, hsl; copies to the clipboard), `history()`                                                  |
| `bar`           | `toggle()`, `show()`, `hide()`, `popup(id:string): string` (toggle a widget's popup on the focused output), `close()`        |
| `privacy`       | `block(on:bool)`, `toggle()`, `status(): string`                                                                             |
| `updates`       | `check()`, `run()`, `status(): string`                                                                                       |
| `tailscale`     | `up()`, `down()`, `toggle()`, `status(): string`                                                                             |
| `vpn`           | `connect(target:string)` ("" fastest, country code, or server like `CH#242`), `disconnect()`, `toggle()`, `status(): string` |
| `reminders`     | `add(line:string): string` ("10m tea", "14:30 call"), `list(): string`, `clear()`                                            |
| `ai`            | `refresh()`, `summary(): string` (JSON)                                                                                      |
| `weather`       | `refresh()`, `get(): string` (JSON)                                                                                          |
| `shell`         | `reload()`, `version(): string`                                                                                              |

### 3.4 Layer surfaces

- Namespace every layer surface `neoshell:<module>` (e.g. `neoshell:bar`,
  `neoshell:launcher`, `neoshell:backdrop`). niri rules match on this, and the namespaces
  must stay stable.
- Keyboard focus: modal surfaces (launcher, carousel, powermenu, polkit,
  outputs, screenshot) use `WlrKeyboardFocus.Exclusive`. Bar/notification
  "focus mode" was planned as `OnDemand`, but niri 26.04 does not give keyboard
  focus to an already-mapped surface that switches to `OnDemand` (tested in
  nested niri, M2b), so focus mode uses `Exclusive` and drops back to `None` on `Esc`.
- Shipped include `~/.config/niri/neoshell/layer-rules.kdl` contains:
  `place-within-backdrop` for `neoshell:backdrop`, `focus-on-type-in-overview`
  for `neoshell:launcher`, fallback `background-effect { blur true }` rules, and
  `block-out-from "screencast"` for notifications and the clipboard panel (on by
  default; `notifications.hideFromScreencast`).

## 4. Visual system — frosted glass

- **`GlassPanel`** is the only way a surface gets a background. It has:
  - a tint fill `Theme.glass.tint` (theme bg at `Theme.glass.alpha`, default 0.55:
    the owner chose the frosted look over legibility on very bright wallpapers;
    `tests/test_theme_contrast.py` holds text over the theme bg to AA and reports
    the white/black worst cases)
  - a 1 px border at `Theme.glass.border` (fg at about 12%), plus an optional 1 px top
    highlight
  - a radius `Theme.radius`
  - `BackgroundEffect.blurRegion: Region { item: panel; radius: Theme.radius }`
- Popups: build them as layer surfaces or `PopupWindow`s with their own
  `GlassPanel`. Never draw a "popup" inside the bar's surface, because it would get
  no blur of its own.
- **Lock, greeter and overview backdrop** draw a full-screen `BlurredWallpaper`
  (`MultiEffect` over the wallpaper `Image`) with plain `GlassPanel`s on top. Lock
  and greeter share this path, which keeps them visually identical. (M0 replaced the
  earlier per-panel `fakeBlur` idea: blurring the whole background is simpler and
  is how hyprlock-style lockscreens look.)
- Global niri `blur {}` settings stay user-owned. neoshell only documents
  recommended values.
- Animations are short (120–180 ms), and every surface honours `Theme.animations: false`.

## 5. Theming

- **Theme = directory** `themes/<name>/` (built-in) or
  `~/.config/neoshell/themes/<name>/` (user; overrides built-ins with the same name):
  - `theme.toml`: colour tokens `bg surface overlay fg muted accent accent2 ok warn
urgent border` (all required, `#rrggbb[aa]`), `mode = "dark"|"light"`, and
    optional `[glass]` (`alpha border highlight radius`) and `[font]` tables that
    override the same config tables key by key (type-checked). Mono font and icon
    theme join `[font]`/a new table when a module first needs them.
  - `backgrounds/`: wallpapers that ship with the theme. The carousel shows them first.
  - optional `overrides/<template-name>` to replace a whole app template.
- **From-wallpaper mode:** `matugen image <wp> -j hex --dry-run` (verify the flags
  against `matugen image --help` and use whatever prints JSON to stdout). A
  helper maps M3 roles to the same token names, so QML only ever sees one schema.
  The named theme still supplies the non-colour tokens.
- **App templates:** `helpers/nsh-theme-render` (python, stdlib only) resolves
  tokens and renders `templates/*` with `{{token}}` substitution into their
  targets (`~/.config/niri/neoshell/colors.kdl`, ghostty theme, GTK
  `gtk.css`, qt6ct colours…). For niri targets, write to a temp file, run
  `niri validate`, and only then move it into place. Each template is opt-in through
  `theme.apply`.
- Starter themes: `onenord` (the owner's nvim palette, in `~/.config/neo/themes/onenord.toml`),
  plus one light theme and one high-contrast theme.

## 6. Migration from DMS (feature-by-feature)

Some services can have only one owner per session. For those, neoshell's
module stays disabled until DMS's copy is off:

| Service            | Owner                                            | Notes                       |
| ------------------ | ------------------------------------------------ | --------------------------- |
| Notifications      | D-Bus `org.freedesktop.Notifications`            | one daemon only             |
| Polkit agent       | per-session registration                         | DMS registers one today     |
| Session lock       | `ext-session-lock`                               | one locker at a time        |
| Idle               | not exclusive, but two idle managers double-lock | disable DMS's idle timeouts |
| Tray watcher       | `StatusNotifierWatcher`                          | first owner wins            |
| Wallpaper/backdrop | visual overlap                                   | disable DMS wallpaper layer |

- First check whether DMS settings can disable each of these individually (look at
  `~/.config/DankMaterialShell/settings.json` and DMS's settings UI). If DMS cannot
  give one up, that module joins the final cutover instead.
- Binds: `nsh binds install` writes `~/.config/niri/neoshell/binds.kdl`, which
  mirrors the `Mod+…` binds from `dms/binds.kdl` with `nsh …` commands. The owner
  swaps the `include` lines in `kdl` one by one. **neoshell never edits
  `kdl` itself.**
- Suggested order: OSD → bar (DMS bar off) → launcher → wallpaper/backdrop →
  screenshot → gamma → outputs → notifications → polkit → idle+lock → tray →
  greeter.

## 7. Keyboard model (applies to every surface)

`components/VimNav` is a single key-handling attached object/mixin that every
surface uses. Bindings are defined once in `keys` (with defaults), so
they can be remapped.

**NORMAL (lists/grids/menus):**

- `j/k` down/up · `h/l` left/right (in grids, tabs and sections) · `gg`/`G` first/last
- `Ctrl+d/u` half-page · count prefix (`5j`)
- `Enter`/`o` activate · `l` drill into a submenu · `h` back out
- `/` or `i` → INSERT in the search field (if the surface has one)
- `Tab`/`Shift+Tab` next/prev section · `x`/`dd` dismiss/delete item where it applies
- `y` yank (copy) the selected value · `?` toggle key-hint overlay · `Esc`/`q` close

**INSERT (any text field):** plain typing. `Esc` → NORMAL. `Ctrl+j/k` and
`Ctrl+n/p` still move the selection, so a quick pick needs no mode switch.
`Enter` activates the selection. `Ctrl+w`/`Ctrl+u` delete a word/line (Qt's
`TextInput` lacks these; add them in a shared `VimTextField` with the launcher, M3).

- **Mode badge:** every text surface shows `INSERT`/`NORMAL` (`ModeBadge`).
- **Key hints:** every surface has a bottom hint row, and `?` expands it. Hints are
  generated from the same binding table, so they cannot drift.
- **Bar focus mode** (`nsh bar focus`): `h/l` move between widgets, `Enter`/`j`
  opens that widget's popup, and inside the popup `j/k` move, `h/l` adjust sliders
  (volume, brightness, gamma), and `Esc` returns to the bar, then releases focus.
- **Mouse** keeps working everywhere. Keyboard support is a requirement, not a
  replacement for the mouse.

## 8. Modules

Each module directory contains the UI, an `IpcHandler`, and its config keys.
Each one is independently enabled.

### 8.1 Bar (`neoshell:bar`)

- One per screen (`Variants` over `Quickshell.screens`), top edge, full width,
  exclusive zone, height around 30 px, glass.
- **Left:** neoshell logo (opens launcher) · niri workspaces for this output
  (focused / occupied / urgent, click or scroll to switch) · focused window title.
- **Centre:** clock + weather (click/`Enter` opens the dashboard) · media (MPRIS) ·
  idle-inhibitor toggle · night-light state.
- **Right:** tray · AI quota (most-used provider %, colour by threshold; opens
  the dashboard AI tab) · CPU/mem · network · bluetooth · audio · battery (when
  present) · notifications (count + DND) · power.
- Widgets are configured per section in `bar.{left,center,right}` as an ordered list
  of ids (DMS-style), so adding a widget means adding one file plus one registry entry.
- Each widget popup is a separate glass `PopupWindow` (see §4).

### 8.2 Launcher (`neoshell:launcher`)

- Centred glass panel with a search field (INSERT on open), a result list and a
  preview/detail pane on wide screens.
- **Providers**, chosen by prefix in the query (and by `nsh launcher mode <name>`):

| prefix     | provider                | source                                                                                                            |
| ---------- | ----------------------- | ----------------------------------------------------------------------------------------------------------------- |
| none       | apps (+ mixed top hits) | `DesktopEntries`, frecency-ranked                                                                                 |
| `>`        | run command             | `$SHELL -lc` (`Ctrl+Enter` runs it in `$TERMINAL`)                                                                |
| `=`        | calculator              | `qalc -t`, also auto-detected when the query looks like math. `Enter` copies the result                           |
| `!`        | windows                 | niri windows. `Enter` → `niri msg action focus-window --id`                                                       |
| `/` or `~` | files                   | `fd` under `$HOME` (debounced, capped, respects `.gitignore`). `Enter` opens with `xdg-open`, `y` copies the path |
| `:`        | unicode/emoji           | bundled `data/unicode.json`. `Enter` copies the character                                                         |
| `?`        | keybinds                | parses the niri config + includes for binds with `hotkey-overlay-title`. `Enter` runs `spawn` binds               |

- Each provider is a JS object `{prefix, name, query(text) -> items, activate(item, mods)}`
  in `modules/launcher/providers/`, so a new provider is one file.
- Desktop actions (e.g. "New private window") appear as a sub-list: `l` on an app
  opens them.
- `focus-on-type-in-overview` integration: map the surface with keyboard focus
  `None`, then switch to `OnDemand` (see niri docs for the exact dance).

### 8.3 Notifications (`neoshell:notifications`, `neoshell:notification-center`)

- `NotificationServer` with actions, images, body markup, `persistence`.
- Popups stack top-right under the bar. Timeouts follow urgency, hover pauses them,
  and critical notifications stay until dismissed.
- **History** lives in a glass side panel, grouped by app and persisted to state
  (capped). NORMAL keys: `j/k`, `Enter` default action, `a` action picker, `x`
  dismiss, `X` clear the group, `D` toggle DND.
- `nsh notifications focus` gives keyboard focus to the visible popups with the
  same keys.

### 8.4 Wallpaper, carousel, overview backdrop

- `neoshell:wallpaper` sits on the Background layer, one per screen, with
  per-output state.
- `neoshell:backdrop` shows the same image blurred (`MultiEffect`) and is placed in
  niri's overview backdrop with `place-within-backdrop`. The overview therefore shows
  a blurred wallpaper.
- **Carousel** (`nsh wallpaper toggleCarousel`): a glass strip of thumbnails
  (`Image` with `sourceSize`, asynchronous).
  - Order: the current theme's backgrounds, then the user directories
    (`wallpaper.dirs`, default `["~/Pictures/walls"]`, recursive).
  - Keys: `h/l` move, `Enter` set on all outputs, `Shift+Enter` set on the focused
    output only, `t` toggles "theme from this wallpaper", `r` random.
- Changing the wallpaper in from-wallpaper mode re-runs theming.

### 8.5 OSD (`neoshell:osd`)

- Small glass pill, bottom centre on the focused output, auto-hides after about 1.2 s.
- Kinds: volume, mic, brightness, caps/num lock, keyboard layout (from the niri
  event), idle inhibit, DND.
- Triggers come from service change signals (Pipewire default sink, etc.), so
  external changes also show the OSD. `nsh osd show` triggers it directly.
- Brightness backend: `brightnessctl` when there is a backlight, otherwise `ddcutil` per
  external monitor (slow, so debounce and do it async).

### 8.6 Screen temperature (`gamma` service)

- Drives `wlsunset` as a child process.
  - **auto:** sunrise/sunset from the `Location` service (§8.17), or fixed
    `{sunrise,sunset}` times if set, with `{dayTemp,nightTemp}`. Until a location
    is known, use the fixed times (default 07:00/19:00).
  - **manual:** a fixed temperature.
  - **off:** no process.
- Every change restarts `wlsunset` with new args. Verify the flags with
  `wlsunset -h` (expected: `-t -T -l -L -S -s -d`).
- The bar indicator and its popup slider (`h/l` ±100 K) use manual mode.

### 8.7 Polkit agent

- `PolkitAgent` + `AuthFlow`. A glass modal on the focused output shows the
  message, the action id (collapsed) and an identity picker when there is more than
  one (`j/k`). Password field in INSERT. `Esc` from NORMAL cancels.
- Reuses `AuthCard` (§8.10).

### 8.8 Monitor profiles (`neoshell:outputs`)

- Profiles are TOML. Hand-written ones go in `toml` (`[outputs.profiles.<name>]`);
  ones saved from the UI go to `~/.local/state/neoshell/outputs.toml` (the shell never
  writes config). A config profile wins over a state one with the same name, and `y`
  in the switcher yanks a profile as a TOML snippet to paste into config. Each output is matched
  by niri's `"make model serial"` name, not the connector, and stores `enabled
mode scale position transform vrr`.
- **Apply:** render `~/.config/niri/neoshell/outputs.kdl` → `niri validate` →
  move it into place. niri hot-reloads it, so the change persists. `niri msg output`
  is used only for live preview while editing.
- **Auto-switch:** when `Quickshell.screens` changes, pick the profile whose output
  set equals the connected set, and notify. If nothing matches, do nothing.
- **Switcher UI:** a glass panel that draws the arrangement as scaled rectangles.
  - In the profile list: `j/k` select, `Enter` apply, `n` new from current, `dd` delete.
  - Edit mode (`e`):
    - `Tab` selects the monitor
    - `hjkl` moves it (`Shift` for a 1 px step); edges snap to neighbours
    - `+`/`-` changes scale, `m` cycles mode, `r` rotates, `Space` enables/disables
    - `s` saves, `Esc` reverts the live preview
- `nsh outputs cycle` steps through profiles valid for the connected set.
  `Mod+P` maps to it (replaces DMS `outputs cycleProfile`).
- Saving also offers to sync the outputs to the greeter (§8.11).

### 8.9 Screenshot (`neoshell:screenshot`)

- **Region:** a fullscreen overlay per output with a frozen frame
  (`ScreencopyView`, non-live), dimmed outside the selection.
  - Mouse drag works.
  - Keyboard: `hjkl` moves the cursor by 20 px (`Shift` = 1 px), `v`/`Space` anchors
    the first corner, `hjkl` then resizes, `o` swaps the active corner, `Tab` selects
    the whole output, `Enter` captures, `Esc` cancels.
  - Capture: hide the overlay, then `grim -g "X,Y WxH"` (global logical coords; grim
    handles scale).
- **Window:** `niri msg action screenshot-window --id <id> --path <file>`, with the id
  picked in a window list like the launcher's `!` provider.
- **Output / all:** `grim -o <output>` / `grim`.
- **Post:** save to `screenshot.dir`
  (`~/Pictures/Screenshots/%Y-%m-%d_%H-%M-%S.png`), copy with `wl-copy`, and
  notify with actions: Edit (`satty`, if installed), Open, Copy path, Delete.
- **OCR / QR modes:** region → `tesseract` / `zbarimg` → clipboard. These replace
  `~/.config/niri/scripts/{ocr,qr}-screenshot`.

### 8.10 Idle manager, lock (shared auth UI)

- **Idle service.** Configurable stages: `dim` (an overlay fades screens) →
  `lock` → `dpms` (`niri msg action power-off-monitors`) → `suspend`. Each stage is
  an `IdleMonitor { timeout; respectInhibitors: true }`, with separate AC and battery
  timeouts.
- **Extra inhibitors** (stasis parity, from the owner's stasis config):
  - MPRIS player playing (`ignoreRemote` option)
  - niri window `app_id` matching `idle.inhibitApps` regexes (defaults:
    `gamescope`, `steam_app_.*`, `pyrogenesis`, `ELDEN RING`)
  - manual toggle
- **logind:** `helpers/nsh-logind` (bash on `gdbus monitor --system`) emits
  `PrepareForSleep`, `Lock` and `Unlock` lines. On `PrepareForSleep true` or
  `loginctl lock-session`, lock immediately. A `systemd-inhibit --what=sleep
--mode=delay` lock is held and released once the lock surface is up.
- **Lock** (`WlSessionLock`):
  - Every screen gets a `WlSessionLockSurface`. The focused screen shows `AuthCard`;
    the others show a clock.
  - PAM config `neoshell` lives in `/etc/pam.d/neoshell`
    (`auth include login`, installed by the setup script).
  - Clear the password on failure, shake, and show the PAM message. Show caps-lock
    and keyboard-layout state.
  - Layout: a large clock + date over the blurred wallpaper (`BlurredWallpaper`, see §4), with
    a glass `AuthCard` (avatar, user name, password field) centred below. A small
    bottom row holds layout, battery, and power actions (suspend, reboot, power off,
    each confirmed).
- **Crash safety:** if quickshell dies while locked, niri keeps the session
  locked. Document recovery: from a TTY, `systemctl --user restart neoshell`, then
  the shell re-locks on start (state flag `locked=true` in the state dir).

### 8.11 Greeter (greetd)

- Same `AuthCard`, clock and `BlurredWallpaper` background as the lockscreen.
  **Differences:** a user picker (`h/l` when there are several users) and a session
  selector (`h/l` cycles; list from `/usr/share/wayland-sessions/*.desktop`, using
  `Name` + `Exec`; currently niri, hyprland, hyprland-uwsm, plasma, plasma-bigscreen).
- Uses the `Greetd` service: `createSession(user)` → `respond(password)` →
  `launch(execArgs, env)`.
  - Remember the last user and session in `/var/cache/neoshell-greeter/` (writable
    by the `greeter` user).
- **NORMAL keys:** `j/k` move between rows (user, session, password, power).
  `h/l` change the value. `i`/`Enter` enters the password field.
- **Theme and outputs sync:** the greeter runs as user `greeter` and cannot read
  `~`. `nsh greeter sync` (uses sudo) copies the following to
  `/var/lib/neoshell-greeter/`, readable by `greeter`:
  - resolved theme tokens
  - the current wallpaper (pre-blurred if there is a cheap system tool, otherwise the
    original)
  - fonts list
  - a rendered `outputs.kdl` for the greeter's niri config
- **Install** (`greeter/install.sh`, needs root, prints every change and backs files
  up first):
  - `/usr/share/neoshell/` (shell tree)
  - `/etc/greetd/neoshell/niri.kdl`
  - `/etc/pam.d/neoshell`
  - `/var/{lib,cache}/neoshell-greeter`
  - the greetd `command` swap, after a `/etc/greetd/config.toml.bak` backup
  - Rollback restores the DMS greeter line.
- **Mock mode** for development: when `Greetd.available` is false or
  `NEOSHELL_GREETER_MOCK=1`, accept the password `test` and print the launch command
  instead of executing it.

### 8.12 Power menu, cheatsheet

- **Power menu:** lock / suspend / logout (`niri msg action quit`) / reboot /
  power off, in a horizontal glass row. `h/l` move, `Enter` select, a confirm step
  for destructive actions, plus a single-letter accelerator per item.
- **Cheatsheet:** the `?` launcher provider shown full-screen and grouped.
  Replaces niri's hotkey overlay.

### 8.13 Clipboard history (`neoshell:clipboard`)

- **Recording:** the shell owns two long-running `Process`es, `wl-paste --type text
--watch cliphist store` and `wl-paste --type image --watch cliphist store`. They
  restart on exit with backoff. `pause(true)` stops them.
- Don't store entries whose MIME offers include `x-kde-passwordManagerHint`
  (password managers set it). Do this with a tiny filter helper between wl-paste and
  cliphist, then verify with Proton Pass.
- Store: cliphist's default db (`~/.cache/cliphist/db`). `clipboard.maxItems`
  maps to `-max-items`.
- **UI:** a glass panel like the launcher, also available as the launcher prefix `;`.
  - Search field (INSERT on open) and a list from `cliphist list`. Image entries show
    thumbnails (decode to a temp file lazily, only for visible rows).
  - Keys: `Enter` copies (`cliphist decode | wl-copy`) and closes. `Shift+Enter`
    copies and pastes. In NORMAL, `dd`/`x` deletes (`cliphist delete`) and `X` wipes
    after a confirm. `p` toggles a preview pane for long text and images.
  - Paste injection: niri has no paste action, so `Shift+Enter` uses `wtype -M ctrl
v -m ctrl` (`/usr/bin/wtype`, installed). Run it after the panel closes and keyboard
    focus has returned, and hide the action if `wtype` is missing.
- Replaces DMS `Mod+V`.

### 8.14 Colour picker (`neoshell:colorpicker`)

- Reuses the screenshot module's frozen `ScreencopyView` overlay (§8.9). Shared
  code lives in `components/FreezeOverlay`.
- A magnifier loupe (about 11×11 px grid at 12× zoom) follows the cursor, with a live
  swatch and value labels. **Moving the mouse moves the loupe** (it tracks the
  pointer continuously); keyboard nudges move the same cursor, so both can mix.
- Keyboard: `hjkl` moves 1 px, `HJKL` 10 px, `Tab` cycles the format (hex → rgb →
  hsl). `Enter`/click picks and copies in the current format, `Esc` cancels.
- Sample the pixel from the frozen frame (`grabToImage` on the view, then
  `pixelColor` at device coords, taking output scale into account). Verify on the
  1.5-scaled Dell outputs against `niri msg pick-color` for the same pixel.
- After a pick: copy, notify with the swatch, and push to a 20-entry history in state.
  `nsh colorpicker history` opens the history list (`j/k`, `Enter` copies,
  `Tab` changes format).
- Replaces DMS `Mod+Alt+C`.

### 8.15 Dashboard (`neoshell:dashboard`)

- A large glass panel dropping from the bar centre (DMS `Mod+O` parity). Tabs are
  switched with `h/l` (when no inner widget has focus), or with `1`–`6`.
  - **Overview:** big clock + date, weather now + next hours, the playing media card,
    the 5 latest notifications, and AI quota bars. Each card is selectable (`j/k`),
    and `Enter` jumps to its tab.
  - **Calendar:** month grid. `hjkl` moves by day/week, `H/L` (or `[`/`]`) by month,
    `t` goes to today, and `w` toggles week numbers (DMS had `showWeekNumber`). No
    events in v1; leave a provider hook for khal/ICS later.
  - **Weather:** current conditions, hourly (24 h) strip and 7-day list. Units come
    from `weather.units` (DMS had `useFahrenheit`; import it).
  - **Notifications:** the same component as the history panel (§8.3), embedded.
  - **Media:** all MPRIS players (`j/k` picks the player). Keys: `Space`
    play/pause, `h/l` prev/next track, `H/L` seek ±10 s, `+/-` volume. Shows art,
    title and a position bar.
  - **AI:** §8.16.
- **Weather service:** Open-Meteo forecast API (no key), using the `Location`
  service. Refresh every 15 min, cache to state so the shell starts with cached
  data offline, and back off on errors. Bar widget: icon + temperature.

### 8.16 AI quotas & stats (`ai` service + dashboard tab + bar widget)

- **Quotas:** `helpers/aiquotas/` is a vendored copy of the plugin's
  `fetch-usage.sh` + `providers/lib.sh` + `providers/claude.sh` + `LICENSE` (Claude
  only in v1; `ai.providers = ["claude"]`). `VENDORED.md` records the upstream
  URL and commit and lists any local patches.
  - Patch only the cache path (`~/.cache/neoshell/ai-quotas/usage.json`) and
    nothing else, so updates stay a re-copy.
  - The plugin's credential lookup (CLI auth files, env vars) is reused as is.
    neoshell never stores API keys. Any extra provider settings go in the
    `[ai]` table and are passed as env vars.
  - Refresh every 5 min, plus on `nsh ai refresh`. Per provider, show %
    used/remaining (follow DMS `displayMode: used`), reset countdown and balance.
- **Local stats (Claude Code only in v1):** `helpers/nsh-ai-stats` (stdlib python) prints JSON with
  totals for today, 7 days and 30 days: input, output, cache read/write tokens, an
  estimated cost, and a per-model breakdown.
  - Claude Code: parse `~/.claude/projects/*/*.jsonl` **incrementally**. Keep
    `{file: (inode, byte_offset)}` plus daily aggregates in
    `~/.cache/neoshell/ai-stats.json`, and only read appended bytes. A full re-parse
    of about 536 MB is not acceptable on a timer. Deduplicate by `message.id` +
    `requestId`, because streamed messages repeat usage lines. Skip
    `model == "<synthetic>"`.
  - Cost: a per-model price table in `helpers/ai-prices.json` (committed and
    editable). Unknown models count tokens but show cost as "—".
  - Runs every 10 min and when the AI tab opens.
- **AI tab:** quota cards (`j/k`). Keys: `Enter` opens the provider's usage page
  (from the vendored provider metadata), `r` refreshes, and `Tab` switches between
  Quotas and Usage. The usage view shows a 30-day sparkline per tool and a model
  table.
- **Bar widget:** the highest-% quota with a ring, coloured `ok`/`warn`/`urgent`
  at 70/90%. A notification fires once per threshold crossing.

### 8.17 Location service

- On start (and every 6 h): if `location.{lat,long}` is set, use it and
  stop there. Otherwise query an IP geolocation endpoint
  (`location.provider`, default `https://ipapi.co/json/`, fallback
  `http://ip-api.com/json/`) with `curl --max-time 5`.
- Cache `{lat, long, city, fetchedAt}` in state and use the cache when offline.
  Round to 2 decimals before storing or passing on.
- Expose `ready`, `lat`, `long`, `city`. Weather and gamma react to changes. A
  VPN exit shows up as a wrong city, so the dashboard weather header shows the
  city and offers a "pin this location / set manually" action.

## 9. Implementation milestones

Each milestone ends with: `mise run check` passing (qmllint, shellcheck, ruff,
niri template validation), the shell running under `mise run run` without
warnings in `mise run logs`, the new IPC targets showing in `qs ipc show`, and a
manual check of the listed acceptance items.

0. **Skeleton.** Repo layout. `mise.toml` (exists; fill in the tasks' scripts).
   `shell.qml`. Config/Theme singletons with live reload. `GlassPanel` (both blur
   paths). `VimNav` + `ModeBadge` + `KeyHints`. `bin/nsh` with `doctor` and
   `install user` (systemd unit via `mise exec`). `dev/niri-nested.kdl`. The
   `onenord` theme.
   _Accept:_ a demo glass panel blurs on niri; editing `toml` re-themes
   live; `nsh shell version` works from a niri bind using the absolute path; `mise
run doctor` reports missing `wlsunset`.
1. **OSD + audio/brightness services.** _Accept:_ volume keys bound to `nsh audio up 5`
   show the OSD; an external `wpctl` change also shows it.
2. **Location + weather services; bar** with all widgets (AI widget shows a
   placeholder until M6) + bar focus mode + widget popups. _Accept:_ DMS bar off;
   every widget is reachable and operable with keys only; weather survives a
   restart while offline.
3. **Launcher** with all 7 providers + overview type-to-search.
   _Accept:_ each prefix works; INSERT/NORMAL behave as in §7.
4. **Clipboard history** (+ launcher `;` provider). _Accept:_ text and image
   entries round-trip; password-manager copies are not stored; `Mod+V` moved
   from DMS (turn off DMS's clipboard watcher first).
5. **Wallpaper + backdrop + carousel + theming pipeline** (named + matugen + templates).
   _Accept:_ overview shows the blurred wallpaper; `nsh theme set X` re-skins the
   shell, niri borders and ghostty; a bad template never breaks the niri config.
6. **AI quotas + stats** (vendor scripts, `nsh-ai-stats`, bar widget). _Accept:_
   numbers match the DMS widget for the same providers; a warm `nsh-ai-stats` run
   is under 1 s; a cold run is measured and reported.
7. **Dashboard** (all 6 tabs). _Accept:_ `Mod+O` parity; every tab is fully usable
   with keys only.
8. **FreezeOverlay → screenshot** (all modes + OCR/QR) **and colour picker**.
   _Accept:_ region select works with keyboard only on a 1.5-scaled output and the
   crop is pixel-correct; the picked colour equals `niri msg pick-color` for the same
   pixel.
9. **Gamma.** 10. **Monitor profiles.** _Accept:_ the 4-monitor layout round-trips
   through save → apply; hotplug picks the matching profile.
10. **Notifications** (DMS notifications off). 12. **Polkit agent.**
    _Accept:_ `pkexec true` shows the glass dialog; cancel works.
11. **Idle + lock** (DMS lock/idle off). _Accept:_ each stage fires; media and app
    inhibitors work; lid/suspend locks before sleep; crash recovery is documented and
    tested in a nested niri (`mise run nested`).
12. **Greeter.** _Accept:_ `mise run greeter:mock` is visually the same as the
    lockscreen apart from the user/session pickers; greeter code calls no mise
    binaries; the real greetd login into niri and Hyprland works; rollback is
    tested.
13. **Cutover + parity sweep:** go through every line in `dms/binds.kdl` again, disable
    `dms.service`, update `kdl` includes, and remove the `dms/*` includes.

## 10. Parity backlog (not in v1 unless promoted)

DMS features the owner binds or shows today that are still outside v1: notepad,
task manager, workspace rename, window-rule creator, dock, system-update widget,
running-apps widget, KDE Connect. Non-Claude AI quota providers and OpenCode
usage stats. Until
neoshell implements them, keep their `dms` binds (or the DMS process) as they are.
Calendar events (khal/ICS) are a later dashboard provider.

## 11. Resolved owner answers (2026-12-03)

- Wallpapers: `~/Pictures/walls` plus each theme's `backgrounds/`.
- Notifications are blocked out of screencasts by default.
- No `aiOverviewControl`. AI is Claude only for now.
- Colour picker loupe follows the mouse.
- All options in `toml`.

## 12. Amendments (owner, 2026-12-05) — these override earlier sections

- **No dashboard.** The clock opens a calendar popup, weather its own popup, AI
  quotas sit right of the tray, notifications live only in the centre. §8.15 and the
  `dashboard` IPC target are gone.
- **No bar focus mode.** The bar never takes the keyboard; everything opens by click,
  keybind or `nsh bar popup <id>`. A popup is its own Exclusive surface (j/k, h/l,
  Enter, Tab to the next popup, Esc/q or a click outside closes).
- **Bar layout:** full width, 40 px (DMS thickness; `[bar] height`). Sections
  `left · centerLeft | center | centerRight · right`, the clock pinned to the exact
  centre. `centerLeft` indicators (privacy, idle, notifications, night light) are
  hidden until hovered (muted) and shown in colour while active. Arch logo far left
  (launcher; right click power menu); DMS-style workspace pills; pointer cursor on
  every clickable thing; clock `ddd d • HH:mm`.
- **Glass blurs what is behind it** (niri layer rule `xray false` for `neoshell:*`).
- New widgets: privacy (mic/camera, soft block), updates (pacman/AUR/mise), media
  (cava + short title, per-player seek/volume/output), audio (icon; volume bars with
  live meters), CPU/RAM process monitors with kill, network (details, Wi-Fi join,
  speed test, QR), Bluetooth (scan on open), Tailscale, Proton VPN (CLI), battery
  (+ power profiles). Updates popup: while a header button is selected, no package
  row is highlighted as well. Works for both niri and umbriel compositors.
  (cava + short title, per-player seek/volume/output), audio (icon; volume bars with
  live meters), CPU/RAM process monitors with kill, network (details, Wi-Fi join,
  speed test, QR), Bluetooth (scan on open), Tailscale, Proton VPN (CLI), battery
  (+ power profiles).
- Launcher: per-mode toggle and in-place mode switch, `@` power menu, optional
  spotlight mode, terminal fallback when `$TERMINAL` is unset. Text fields are pills.
- Screenshots follow Omarchy's Omasnap (smart click/drag, modes, aspect lock,
  scrolling capture, recents shelf). Reminders in the notification centre (`R`).

Notation: `x.y` in this document means key `y` in table `[x]` of `toml`.
