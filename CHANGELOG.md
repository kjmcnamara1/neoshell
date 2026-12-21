# Changelog

Notable changes to neoshell. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and versions follow [Semantic Versioning](https://semver.org/). Add entries under `[Unreleased]` with
the change; `mise run release x.y.z` stamps the section and uses it as the GitHub release notes.

## [Unreleased]

### Added

- CPU and memory popups: `v` starts a line selection (`j`/`k` extend it, `v`
  or `Esc` ends it); `x` / `dd` terminates, `X` kills and `y` copies the pids
  of every selected process at once (`[keys.popup] visual`). The list stops
  re-sorting while the selection is up.

## [0.4.4] - 2026-12-21

### Fixed

- A long password no longer spills out of the lock screen and greeter password
  field: the dots shrink to fit (down to half size), then the field scrolls.
- Antigravity quota no longer falls back to the stale status-line snapshot
  after `agy` 1.6+ moved its keyring entry to `antigravity-unified` and the
  direct quota endpoint began returning unwindowed per-model stubs. The
  provider now reads `agy usage --json` directly (falling back to the
  `antigravity-unified` / `antigravity` keyring entries and T3 Code sign-ins,
  while skipping empty per-model stubs).

## [0.4.3] - 2026-12-18

### Fixed

- `nsh brightness up/down` now works on laptop panels: the Brightness service
  only spoke DDC/CI, so internal displays (no DDC entry) silently did nothing
  and showed no OSD. It falls back to the sysfs backlight, written through
  logind's `SetBrightness` (the sysfs file is root-only without a udev rule).

## [0.4.2] - 2026-12-18

### Fixed

- Greeter now remembers the last session: `ShellState` gained a synchronous
  `saveNow()` flush, called on launch before the greeter compositor quits.
  The debounced save never fired (the process died with the compositor), so
  the greeter always fell back to the first session alphabetically.

## [0.4.1] - 2026-12-16

### Added

- AI popup gained a refresh button in its header, next to the edit
  AGENTS.md button (it calls the same refresh as the `r` key).
- AI popup's 30-day usage chart now draws dim red vertical divider lines where
  the selected agent's weekly quota reset (Gemini buckets only for
  Antigravity), splitting the chart into weekly periods.

### Changed

- Notification history is now strictly chronological (newest first): the app
  header now only groups consecutive notifications from the same app, instead
  of pulling all of an app's notifications together out of time order.

### Fixed

- AI popup Claude costs are back: replies routed through the Caveman proxy report
  model `caveman-auto`, which is not in the price table, so they priced at $0.00.
  `nsh-ai-stats` now resolves `caveman-auto` to the model Caveman actually routed
  to (from its request log in `~/.caveman/caveman.db`) before pricing.
- Lock screen and bar clocks now resync immediately on wake from sleep instead
  of staying on the pre-sleep minute on monitors that stay connected across
  suspend.
- AI popup no longer shows "Antigravity is not signed in" an hour after agy was
  last used: the quota helper renews the expired access token itself from the
  keyring refresh token (agy's public OAuth client, as agy does) and writes the
  new token back to the keyring.

## [0.4.0] - 2026-12-11

### Added

- Media popup cards now show a rounded track thumbnail when the player provides artwork.
- `[bar] mediaLocalOnly = true` (default) filters remote MPRIS bridges (KDE
  Connect, GSConnect, Valent) out of the media popup so it only lists
  playbacks from this device.
- `[theme] apply` now supports `"kde"`, rendering a KDE colour scheme to
  `~/.local/share/color-schemes/Neoshell.colors` (usable with `qt6ct-kde` and
  KDE apps).
- Hovering a bar widget shows a small rounded-rectangle label under the bar
  with the widget's name (e.g. "Memory" over `mem`, "Caps Lock" over
  `capslock`).
- On umbriel, an `overview` keybind submap is now entered while the overview
  is open and left when it closes, so `submap[overview],…` binds in the
  umbriel config only fire in the overview (workspace overview and spread
  alike, whatever opened them). No-op on niri, which has no submaps.
  `[umbriel] overviewSubmap = true` turns the sync on (off by default; an
  active submap is left immediately when disabled).
- `nsh` IPC now targets whichever neoshell is running — this install's shell
  if up, else the packaged (`/usr/share/neoshell`) or dev-checkout
  (`~/Projects/neoshell`) one — so one `nsh` on PATH works under either.
  `NEOSHELL_SHELL` still pins the target.
- Weather popup daily forecast boxes now show the moon phase glyph (and include
  the phase name when copying a day); precipitation chances are colour-coded by
  severity, and weather icons render multi-colour layers (yellow sun, gray
  clouds, blue rain).

### Changed

- AI popup 30-day usage graphs now stack and colour-code each day's bar by
  model, with matching colour swatches in the 30-day model table.
- AI bar widget colour now follows the default agent's quota by default.
  `D` in the AI popup (or `nsh ai setDefault <id>`) makes the selected agent
  the system default (a star on its card; again unsets). `[ai] barQuota = "highest"` restores
  colouring by the fullest window among all agents; with no default set (or
  no quota data for it) `"default"` falls back to that too.
  `nsh ai openDefault` opens the default agent in a terminal (for a
  keybind); `nsh ai defaultCommand` prints its command.
- Bar `shortcuts` indicator now follows `capslock`: hidden unless active (no
  longer shown muted in the hover-revealed group), lit in the theme's
  `accent2` colour, with an OSD flash when toggled.
- Bar `windows` widget now shows only windows on the output's active workspace.

### Fixed

- `nsh` said "neoshell is not running" in terminals started outside the
  graphical session (tmux, tuios): it now takes `WAYLAND_DISPLAY` from
  `systemd --user` when its own is missing or stale. `mise run live:dev` does
  the same, so it no longer crashes there falling back to X11.
- AI popup usage cards: the token and message counts no longer spill out of
  their cards; each gets its own line and the cards grow to fit.
- Keyboard-shortcuts OSD icon sat right of centre in its pill (asymmetric
  glyph side bearings); icon-only OSDs now centre on the glyph's ink.
- Elden Ring now inhibits idle by default: under Proton/XWayland its window is
  `eldenring.exe` titled `ELDEN RING™`, which the old `^ELDEN RING$`
  pattern in `[idle] inhibitApps` never matched.
- AI popup no longer shows "Claude login expired" after Claude Code has been
  idle for 8 hours: the quota helper renews the expired access token itself
  (writing the new tokens back to `~/.claude/.credentials.json`, as Claude Code
  does), and a stored login error clears as soon as the credentials change.

## [0.3.0] - 2026-12-09

### Added

- Bar `shortcuts` indicator: a keyboard lights up while the compositor's manual
  keyboard-shortcuts passthrough is on for the focused window (umbriel
  `shortcuts-inhibit-toggle` on Mod+Escape, spawned `nsh shortcuts toggleInhibit`
  on release — neither compositor reports the state over IPC, so this mirrors it).

## [0.2.0] - 2026-12-09

### Added

- Commit messages must be [Conventional Commits](https://www.conventionalcommits.org): `mise install`
  sets up a `commit-msg` hook that rejects anything else.
- This changelog. `mise run release` refuses to release while `[Unreleased]` is empty.
- The greeter runs in umbriel as well as niri: `greeter/install.sh [niri|umbriel]` picks the
  compositor, and defaults to umbriel when it is installed. Rerunning it with the other compositor
  switches the greeter and keeps the original greetd command for `--rollback`.
- `nsh greeter install [niri|umbriel] [--dry-run|--rollback]` runs the greeter install script with sudo.
- `nsh greeter sync` also copies the umbriel monitor layout (`outputs.toml`) for the greeter.
- App templates for Qt and fuller GTK: `[theme] apply` accepts `qt5`/`qt6`, which render a
  qt5ct/qt6ct colour scheme (`~/.config/qt{5,6}ct/colors/neoshell.conf`; select "Neoshell" under
  Appearance in qt5ct/qt6ct once), and the `gtk3`/`gtk4` template now also defines the classic
  GTK3 `theme_*` colours alongside the libadwaita ones.

### Changed

- The Agents popup now tracks OpenCode usage in tokens instead of dollars:
  `nsh-ai-stats` ignores opencode's recorded per-message cost (subscription/free
  models), so OpenCode totals and the daily sparkline show tokens, like Antigravity.

### Fixed

- System Update popup: while a header button is selected, no package row is
  highlighted as well.

## [0.1.0] - 2026-12-09

First packaged release.

### Added

- AUR package `neoshell`: installs to `/usr/share/neoshell`, with `/usr/bin/nsh` and a
  `neoshell.service` systemd user unit. Each published GitHub release updates the AUR package.
- `mise run release x.y.z` bumps the version, tags, pushes and creates the GitHub release.
- `nsh doctor` shows Nerd Font icons, colours and aligned columns, and names the package for each
  missing tool.

### Changed

- cliphist and satty come from pacman instead of the repo's `mise.toml`.
- `nsh install user` writes a unit that starts `qs` directly, without `mise exec`.
- `greeter/install.sh` no longer copies the shell tree when the neoshell package provides it.

[Unreleased]: https://github.com/kjmcnamara1/neoshell/compare/v0.4.4...HEAD
[0.4.4]: https://github.com/kjmcnamara1/neoshell/compare/v0.4.3...v0.4.4
[0.4.3]: https://github.com/kjmcnamara1/neoshell/compare/v0.4.2...v0.4.3
[0.4.2]: https://github.com/kjmcnamara1/neoshell/compare/v0.4.1...v0.4.2
[0.4.1]: https://github.com/kjmcnamara1/neoshell/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/kjmcnamara1/neoshell/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/kjmcnamara1/neoshell/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/kjmcnamara1/neoshell/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/kjmcnamara1/neoshell/releases/tag/v0.1.0
