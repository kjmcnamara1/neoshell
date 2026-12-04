# neoshell — design & implementation handoff

Status: **draft, awaiting owner approval** · Target: niri 26.04, quickshell 0.3.2 (Arch)

A Quickshell desktop shell for niri in the spirit of Omarchy: a thin top bar,
a spotlight launcher, frosted-glass surfaces everywhere, every element callable
from the command line, every element fully keyboard-driven with vim keys. It
replaces Dux Modular Shell (DMS, `dux-shell` 2.1.2), which the owner runs today,
piece by piece.

## 1. Decisions already made (do not re-litigate)

| Topic | Decision |
|---|---|
| Name | Project / quickshell config / greeter: **neoshell**. CLI: **`neo`**. |
| Migration | **Feature-by-feature swap.** Every module has an `enabled` flag; DMS keeps running and hands over one module at a time. Greeter swaps last. |
| Theming | **Omarchy-style named themes** (palette + matching wallpapers) **plus optional "from wallpaper" mode via matugen**. Themes also re-skin external apps through templates. |
| Keys | **Vim modal.** Text surfaces open in INSERT; `Esc` → NORMAL (hjkl etc.); `Esc` in NORMAL closes. Surfaces without text input are always NORMAL. |
| Code | **QML/JS + small shell/Python helpers** called through `Process`. No compiled daemon. |
| Bar | **Full-width frosted strip on the top edge** (Omarchy-like). |
| Auth | **Password only in v1**; auth component designed so fprintd can be added later. |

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
- **Missing, must be added as deps:** `wlsunset` (gamma). Optional: `satty`
  (screenshot editor), `brightnessctl` (laptop backlight).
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
  shell/                 quickshell config root (symlinked to ~/.config/quickshell/neoshell)
    shell.qml            user-session entrypoint  (qs -c neoshell)
    greeter.qml          greeter entrypoint       (qs -p /usr/share/neoshell/greeter.qml)
    config/              Config singleton (JsonAdapter over ~/.config/neoshell/config.json)
    theme/               Theme singleton (tokens), ThemeLoader
    services/            singletons, no UI: Niri, Audio, Brightness, Notifs, Idle, Gamma,
                         Outputs, Wallpapers, Media, Network, Bt, Battery, Logind, Apps
    components/          GlassPanel, GlassPopup, VimList, VimGrid, VimTextField,
                         ModeBadge, KeyHints, AuthCard, Clock, Icon
    modules/             one dir per feature, each with an IpcHandler + enabled flag
      bar/ launcher/ notifications/ osd/ wallpaper/ backdrop/ lock/ idle/ polkit/
      screenshot/ outputs/ powermenu/ gamma/ cheatsheet/
    data/                generated, committed: unicode.json
  bin/neo                CLI wrapper (bash)
  helpers/               python/bash helpers: theme render, unicode gen, logind watch,
                         greeter sync, screenshot post-processing
  niri/                  include templates (layer rules, binds) installed into
                         ~/.config/niri/neoshell/
  greeter/               greetd niri config template, pam file, install script
  themes/                built-in themes (each: theme.json + backgrounds/)
  templates/             app templates (niri colors, ghostty, gtk css, …)
```

### 3.1 Process model
- **User session:** one quickshell instance, `qs -c neoshell -n`, started by a
  systemd user unit `neoshell.service` (`PartOf=graphical-session.target`), the
  same way `dms.service` is set up today. The unit **must not** start while DMS
  holds single-owner services (see §6).
- **Greeter:** greetd → `niri -c /etc/greetd/neoshell/niri.kdl` → spawn-at-startup
  `qs -p /usr/share/neoshell/greeter.qml`. After `Greetd.launch(...)` succeeds,
  the greeter quits niri (`niri msg action quit --skip-confirmation`).

### 3.2 Config
- `~/.config/neoshell/config.json` is read through `FileView { watchChanges: true }` +
  `JsonAdapter`, so edits apply live. The settings UI and `neo config set` write back
  to the same file.
- Sections: `modules.<name>.enabled`, `bar`, `launcher`, `notifications`, `idle`,
  `gamma`, `screenshot`, `wallpaper`, `theme`, `keys`.
- Missing keys fall back to defaults in `config/Defaults.qml`. Never crash on an
  invalid file: keep the last good config and show a notification.
- State (not config) goes to `~/.local/state/neoshell/`: notification history,
  current wallpaper per output, last theme, launcher frecency.

### 3.3 IPC + CLI
- Each module owns `IpcHandler { target: "<module>" }`.
- `bin/neo` maps `neo <target> <fn> [args…]` to `qs -c neoshell ipc call <target>
  <fn> [args…]`. It also has a few subcommands that need no running shell (`neo
  theme render`, `neo greeter sync`, `neo doctor`, `neo binds install`).
- `neo ipc show` prints all targets. Fish completions are generated from `qs ipc show`.
- **Required targets / functions (v1):**

| target | functions |
|---|---|
| `bar` | `toggle()`, `show()`, `hide()`, `focus()` (keyboard-navigate widgets) |
| `launcher` | `toggle()`, `open(query:string)`, `mode(name:string)` (apps, files, run, calc, windows, unicode, keys) |
| `notifications` | `toggleHistory()`, `focus()`, `dismissAll()`, `dnd(on:bool)`, `toggleDnd()` |
| `osd` | `show(kind:string, value:real)` |
| `audio` | `up(step:int)`, `down(step:int)`, `mute()`, `micMute()` (each also triggers the OSD) |
| `brightness` | `up(step:int)`, `down(step:int)` |
| `wallpaper` | `toggleCarousel()`, `set(path:string)`, `setFor(output:string, path:string)`, `next()`, `random()` |
| `theme` | `set(name:string)`, `fromWallpaper(on:bool)`, `list(): string`, `reload()` |
| `lock` | `lock()`, `isLocked(): bool` |
| `idle` | `inhibit(on:bool)`, `toggleInhibit()`, `status(): string` |
| `gamma` | `mode(m:string)` (auto, manual, off), `temp(k:int)`, `toggle()` |
| `outputs` | `toggle()` (switcher UI), `apply(profile:string)`, `cycle()`, `save(name:string)`, `list(): string` |
| `screenshot` | `region()`, `window()`, `output()`, `all()`, `ocr()`, `qr()` |
| `powermenu` | `toggle()` |
| `cheatsheet` | `toggle()` |
| `shell` | `reload()`, `version(): string` |

### 3.4 Layer surfaces
- Namespace every layer surface `neoshell:<module>` (e.g. `neoshell:bar`,
  `neoshell:launcher`, `neoshell:backdrop`). niri rules match on this, and the namespaces
  must stay stable.
- Keyboard focus: modal surfaces (launcher, carousel, powermenu, polkit,
  outputs, screenshot) use `WlrKeyboardFocus.Exclusive`. Bar/notification
  "focus mode" uses `OnDemand` and drops back to `None` on `Esc`.
- Shipped include `~/.config/niri/neoshell/layer-rules.kdl` contains:
  `place-within-backdrop` for `neoshell:backdrop`, `focus-on-type-in-overview`
  for `neoshell:launcher`, fallback `background-effect { blur true }` rules, and
  `block-out-from "screencast"` for notifications (configurable).

## 4. Visual system — frosted glass

- **`GlassPanel`** is the only way a surface gets a background. It has:
  - a tint fill `Theme.glass.tint` (surface colour at `Theme.glass.alpha`, default 0.55)
  - a 1 px border at `Theme.glass.border` (fg at about 12%), plus an optional 1 px top
    highlight
  - a radius `Theme.radius`
  - `BackgroundEffect.blurRegion: Region { item: panel; radius: Theme.radius }`
- Popups: build them as layer surfaces or `PopupWindow`s with their own
  `GlassPanel`. Never draw a "popup" inside the bar's surface, because it would get
  no blur of its own.
- **`GlassPanel { fakeBlur: true }`** is for lock and greeter. It renders a
  `MultiEffect` blur of the wallpaper `Image` clipped to the panel. Lock and greeter
  share this path, which keeps them visually identical.
- Global niri `blur {}` settings stay user-owned. neoshell only documents
  recommended values.
- Animations are short (120–180 ms), and every surface honours `Theme.animations: false`.

## 5. Theming

- **Theme = directory** `themes/<name>/` (built-in) or
  `~/.config/neoshell/themes/<name>/` (user; overrides built-ins with the same name):
  - `theme.json`: tokens `bg surface overlay fg muted accent accent2 ok warn
    urgent border`, plus `glass {alpha, border, highlight}`, `radius`, `font`,
    `monoFont`, `iconTheme`, `mode: dark|light`.
  - `backgrounds/`: wallpapers that ship with the theme. The carousel shows them first.
  - optional `overrides/<template-name>` to replace a whole app template.
- **From-wallpaper mode:** `matugen image <wp> -j hex --dry-run` (verify the flags
  against `matugen image --help` and use whatever prints JSON to stdout). A
  helper maps M3 roles to the same token names, so QML only ever sees one schema.
  The named theme still supplies the non-colour tokens.
- **App templates:** `helpers/neo-theme-render` (python, stdlib only) resolves
  tokens and renders `templates/*` with `{{token}}` substitution into their
  targets (`~/.config/niri/neoshell/colors.kdl`, ghostty theme, GTK
  `gtk.css`, qt6ct colours…). For niri targets, write to a temp file, run
  `niri validate`, and only then move it into place. Each template is opt-in through
  `config.theme.apply`.
- Starter themes: `onenord` (the owner's nvim palette, in `~/.config/neo/themes/onenord.toml`),
  plus one light theme and one high-contrast theme.

## 6. Migration from DMS (feature-by-feature)

Some services can have only one owner per session. For those, neoshell's
module stays disabled until DMS's copy is off:

| Service | Owner | Notes |
|---|---|---|
| Notifications | D-Bus `org.freedesktop.Notifications` | one daemon only |
| Polkit agent | per-session registration | DMS registers one today |
| Session lock | `ext-session-lock` | one locker at a time |
| Idle | not exclusive, but two idle managers double-lock | disable DMS's idle timeouts |
| Tray watcher | `StatusNotifierWatcher` | first owner wins |
| Wallpaper/backdrop | visual overlap | disable DMS wallpaper layer |

- First check whether DMS settings can disable each of these individually (look at
  `~/.config/DankMaterialShell/settings.json` and DMS's settings UI). If DMS cannot
  give one up, that module joins the final cutover instead.
- Binds: `neo binds install` writes `~/.config/niri/neoshell/binds.kdl`, which
  mirrors the `Mod+…` binds from `dms/binds.kdl` with `neo …` commands. The owner
  swaps the `include` lines in `config.kdl` one by one. **neoshell never edits
  `config.kdl` itself.**
- Suggested order: OSD → bar (DMS bar off) → launcher → wallpaper/backdrop →
  screenshot → gamma → outputs → notifications → polkit → idle+lock → tray →
  greeter.

## 7. Keyboard model (applies to every surface)

`components/VimNav` is a single key-handling attached object/mixin that every
surface uses. Bindings are defined once in `config.keys` (with defaults), so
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
`Enter` activates the selection. `Ctrl+w`/`Ctrl+u` delete a word/line.

- **Mode badge:** every text surface shows `INSERT`/`NORMAL` (`ModeBadge`).
- **Key hints:** every surface has a bottom hint row, and `?` expands it. Hints are
  generated from the same binding table, so they cannot drift.
- **Bar focus mode** (`neo bar focus`): `h/l` move between widgets, `Enter`/`j`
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
- **Centre:** clock (popup: calendar, `h/l` month) · media (MPRIS; popup with
  controls) · idle-inhibitor toggle · night-light state.
- **Right:** tray · CPU/mem · network · bluetooth · audio · battery (when present) ·
  notifications (count + DND) · power.
- Widgets are configured per section in `config.bar.{left,center,right}` as an ordered list
  of ids (DMS-style), so adding a widget means adding one file plus one registry entry.
- Each widget popup is a separate glass `PopupWindow` (see §4).

### 8.2 Launcher (`neoshell:launcher`)
- Centred glass panel with a search field (INSERT on open), a result list and a
  preview/detail pane on wide screens.
- **Providers**, chosen by prefix in the query (and by `neo launcher mode <name>`):

| prefix | provider | source |
|---|---|---|
| none | apps (+ mixed top hits) | `DesktopEntries`, frecency-ranked |
| `>` | run command | `$SHELL -lc` (`Ctrl+Enter` runs it in `$TERMINAL`) |
| `=` | calculator | `qalc -t`, also auto-detected when the query looks like math. `Enter` copies the result |
| `!` | windows | niri windows. `Enter` → `niri msg action focus-window --id` |
| `/` or `~` | files | `fd` under `$HOME` (debounced, capped, respects `.gitignore`). `Enter` opens with `xdg-open`, `y` copies the path |
| `:` | unicode/emoji | bundled `data/unicode.json`. `Enter` copies the character |
| `?` | keybinds | parses the niri config + includes for binds with `hotkey-overlay-title`. `Enter` runs `spawn` binds |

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
- `neo notifications focus` gives keyboard focus to the visible popups with the
  same keys.

### 8.4 Wallpaper, carousel, overview backdrop
- `neoshell:wallpaper` sits on the Background layer, one per screen, with
  per-output state.
- `neoshell:backdrop` shows the same image blurred (`MultiEffect`) and is placed in
  niri's overview backdrop with `place-within-backdrop`. The overview therefore shows
  a blurred wallpaper.
- **Carousel** (`neo wallpaper toggleCarousel`): a glass strip of thumbnails
  (`Image` with `sourceSize`, asynchronous).
  - Order: the current theme's backgrounds, then the user directories
    (`config.wallpaper.dirs`).
  - Keys: `h/l` move, `Enter` set on all outputs, `Shift+Enter` set on the focused
    output only, `t` toggles "theme from this wallpaper", `r` random.
- Changing the wallpaper in from-wallpaper mode re-runs theming.

### 8.5 OSD (`neoshell:osd`)
- Small glass pill, bottom centre on the focused output, auto-hides after about 1.2 s.
- Kinds: volume, mic, brightness, caps/num lock, keyboard layout (from the niri
  event), idle inhibit, DND.
- Triggers come from service change signals (Pipewire default sink, etc.), so
  external changes also show the OSD. `neo osd show` triggers it directly.
- Brightness backend: `brightnessctl` when there is a backlight, otherwise `ddcutil` per
  external monitor (slow, so debounce and do it async).

### 8.6 Screen temperature (`gamma` service)
- Drives `wlsunset` as a child process.
  - **auto:** sunrise/sunset from `config.gamma.{lat,long}` or fixed
    `{sunrise,sunset}` times, with `{dayTemp,nightTemp}`.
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
- Profiles live in `~/.config/neoshell/outputs/<name>.json`. Each output is matched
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
- `neo outputs cycle` steps through profiles valid for the connected set.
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
- **Post:** save to `config.screenshot.dir`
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
  - niri window `app_id` matching `config.idle.inhibitApps` regexes (defaults:
    `gamescope`, `steam_app_.*`, `pyrogenesis`, `ELDEN RING`)
  - manual toggle
- **logind:** `helpers/neo-logind` (bash on `gdbus monitor --system`) emits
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
  - Layout: a large clock + date over the blurred wallpaper (fakeBlur, see §4), with
    a glass `AuthCard` (avatar, user name, password field) centred below. A small
    bottom row holds layout, battery, and power actions (suspend, reboot, power off,
    each confirmed).
- **Crash safety:** if quickshell dies while locked, niri keeps the session
  locked. Document recovery: from a TTY, `systemctl --user restart neoshell`, then
  the shell re-locks on start (state flag `locked=true` in the state dir).

### 8.11 Greeter (greetd)
- Same `AuthCard`, clock and fakeBlur background as the lockscreen.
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
  `~`. `neo greeter sync` (uses sudo) copies the following to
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

## 9. Implementation milestones

Each milestone ends with: `qmllint` clean on touched files, the shell running
under `qs -c neoshell` without warnings in the log, the new IPC targets showing
in `qs ipc show`, and a manual check of the listed acceptance items.

0. **Skeleton.** Repo layout; `shell.qml`; Config/Theme singletons with live reload;
   `GlassPanel` (both blur paths); `VimNav` + `ModeBadge` + `KeyHints`; `bin/neo`;
   systemd user unit; `neo doctor` (checks deps from §2); `onenord` theme.
   *Accept:* a demo glass panel blurs on niri; editing `config.json` re-themes
   live; `neo shell version` works.
1. **OSD + audio/brightness services.** *Accept:* volume keys bound to `neo audio up 5`
   show the OSD; an external `wpctl` change also shows it.
2. **Bar** with all widgets + bar focus mode + widget popups. *Accept:* DMS bar
   off; every widget is reachable and operable with keys only.
3. **Launcher** with all 7 providers + overview type-to-search.
   *Accept:* each prefix works; INSERT/NORMAL behave as in §7.
4. **Wallpaper + backdrop + carousel + theming pipeline** (named + matugen + templates).
   *Accept:* overview shows the blurred wallpaper; `neo theme set X` re-skins the
   shell, niri borders and ghostty; a bad template never breaks the niri config.
5. **Screenshot** (all modes + OCR/QR). *Accept:* region select works with keyboard
   only on a 1.5-scaled output, and the crop is pixel-correct.
6. **Gamma.** 7. **Monitor profiles.** *Accept:* the 4-monitor layout round-trips through
   save → apply; hotplug picks the matching profile.
8. **Notifications** (DMS notifications off). 9. **Polkit agent.**
   *Accept:* `pkexec true` shows the glass dialog; cancel works.
10. **Idle + lock** (DMS lock/idle off). *Accept:* each stage fires; media and app
    inhibitors work; lid/suspend locks before sleep; crash recovery is documented and
    tested in a nested niri.
11. **Greeter.** *Accept:* the mock greeter in nested niri is visually the same as
    the lockscreen apart from the user/session pickers; the real greetd login into
    niri and Hyprland works; rollback is tested.
12. **Cutover + parity sweep:** go through every line in `dms/binds.kdl` again, disable
    `dms.service`, update `config.kdl` includes, and remove the `dms/*` includes.

## 10. Parity backlog (not in v1 unless promoted)

These are DMS features the owner binds today that are outside the requested list:
clipboard history (`Mod+V`), notepad, task manager, colour picker, workspace rename,
window-rule creator, dashboard, dock, plugins (aiQuotas, aiOverviewControl),
weather widget, system-update widget, running-apps widget. Until neoshell
implements them, keep their `dms` binds (or the DMS process) as they are.

## 11. Open questions for the owner (non-blocking)
- Wallpaper directories other than the themes' `backgrounds/`?
- Location for auto gamma: fixed lat/long in config (recommended) or
  sunrise/sunset times?
- Should notifications be blocked out of screencasts by default?
