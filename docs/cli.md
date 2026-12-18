# nsh and IPC reference

`nsh` is neoshell's CLI (`bin/nsh`). It has a few local subcommands and passes
everything else to the running shell as `qs ipc call <target> <function> [args]`.
`nsh ipc show` prints the live list with types. Functions marked → return text
(usually JSON); the rest return nothing. Arguments are positional strings,
`true`/`false`, or numbers.

`tests/test_docs_cli.py` fails when an IPC function is missing here.

## Local subcommands

| Command                                                       | What it does                                                                                                                              |
| ------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `nsh help`                                                    | Usage.                                                                                                                                    |
| `nsh ipc show`                                                | Every IPC target and function of the running shell, with types.                                                                           |
| `nsh config check`                                            | Validate `~/.config/neoshell/config.toml` against `shell/config/defaults.toml`.                                                           |
| `nsh config edit`                                             | Open it in `$EDITOR` (created with a header if missing).                                                                                  |
| `nsh config path`                                             | Print its path.                                                                                                                           |
| `nsh doctor`                                                  | Required, compositor and optional packages (`deps_table`), config, and DMS conflicts.                                                     |
| `nsh greeter install [niri\|umbriel] [--dry-run\|--rollback]` | Run `greeter/install.sh` with sudo: greetd command, greeter compositor config, `/etc/pam.d/neoshell`. Defaults to umbriel when installed. |
| `nsh greeter sync [--dir DIR]`                                | Copy theme, wallpaper, keys and fonts where the greeter (user `greeter`) can read them.                                                   |
| `nsh install user [--dry-run]`                                | Write `~/.config/systemd/user/neoshell.service` for this checkout (not enabled). The package ships its own.                               |
| `nsh <target> <function> [args…]`                             | Call the running shell (below). Exits non-zero when it is not running.                                                                    |

## IPC targets

### shell

| Call                           |                                                     |
| ------------------------------ | --------------------------------------------------- |
| `nsh shell version` →          | neoshell version.                                   |
| `nsh shell reload`             | Reload the whole shell (QML and config).            |
| `nsh shell resetState`         | Forget all runtime state (`state.json`).            |
| `nsh shell configError` →      | The current config error, or empty.                 |
| `nsh shell configWarnings` →   | Config warnings (unknown keys …).                   |
| `nsh shell configGet <path>` → | One merged config value as JSON, e.g. `bar.height`. |
| `nsh shell themeGet <key>` →   | One theme value, e.g. `name`, `accent`.             |

### bar

| Call                               |                                                                                                               |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `nsh bar toggle` / `show` / `hide` | Hide or show the bar on every output (persists).                                                              |
| `nsh bar popup <widget id>` →      | Toggle that widget's popup on the focused output (ids below); a widget without a popup gets its click action. |
| `nsh bar close`                    | Close the open popup.                                                                                         |

The widget has to be in the focused output's bar, or the call returns an error.

- With a popup: `ai`, `audio`, `battery`, `bluetooth`, `clock` (calendar), `cpu`, `mem`, `media`, `network`, `nightlight`, `tailscale`, `tray` (the tray items, then the chosen one's menu), `updates`, `vpn`, `weather`.
- Without a popup (the call does the click action): `camera` (block or unblock the camera), `idle` (toggle the idle inhibitor), `logo` (open the launcher), `mic` (mute or unmute the mic), `notifications` (open or close the notification centre).
- No action: `title`, `workspaces`.

### launcher

| Call                        |                                                                                                                                                                                          |
| --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nsh launcher toggle`       | Open in the default mode, or close it if that mode is showing.                                                                                                                           |
| `nsh launcher mode <name>`  | Same for a mode: `apps`, `run`, `calc`, `windows`, `files`, `unicode`, `compose`, `keys`, `clipboard`, `colors`, `power` (and `spotlight` when on). Another open mode switches in place. |
| `nsh launcher open <query>` | Open with text typed (prefixes pick the mode: `>` run, `=` calc, `!` windows, `~` files, `:` unicode, `+` compose, `?` keys, `;` clipboard, `#` colours, `@` power).                     |
| `nsh launcher resume`       | Reopen with the text (prefix and search) it last closed with.                                                                                                                            |
| `nsh launcher close`        | Close.                                                                                                                                                                                   |

### notifications

| Call                                         |                                                 |
| -------------------------------------------- | ----------------------------------------------- |
| `nsh notifications toggleHistory`            | The notification centre.                        |
| `nsh notifications focus`                    | Keyboard on the popups.                         |
| `nsh notifications dismissAll`               | Dismiss every popup.                            |
| `nsh notifications dnd <bool>` / `toggleDnd` | Do not disturb.                                 |
| `nsh notifications status` →                 | `{enabled, dnd, historyOpen, history, popups}`. |

### reminders

| Call                                  |                                                                                                                      |
| ------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `nsh reminders add "<when> <text>"` → | `10m tea`, `1h30m stretch`, `14:30 call`, `7pm dinner`; `ok` or the parse error. Fires a critical notification once. |
| `nsh reminders list` →                | Pending reminders.                                                                                                   |
| `nsh reminders clear`                 | Drop them all.                                                                                                       |

### screenshot

| Call                                       |                                                                       |
| ------------------------------------------ | --------------------------------------------------------------------- |
| `nsh screenshot region`                    | The overlay (smart click window/screen, drag region; `?` lists keys). |
| `nsh screenshot scroll`                    | The overlay with scrolling capture armed.                             |
| `nsh screenshot ocr` / `qr`                | The overlay with text / QR parsing selected.                          |
| `nsh screenshot window` / `output` / `all` | Capture the focused window / focused output / every output at once.   |

### colorpicker

| Call                                   |                                       |
| -------------------------------------- | ------------------------------------- |
| `nsh colorpicker pick <hex\|rgb\|hsl>` | The round loupe; Enter/click copies.  |
| `nsh colorpicker history`              | Picked colours in the launcher (`#`). |

### windowinfo

| Call                                |                                                                |
| ----------------------------------- | -------------------------------------------------------------- |
| `nsh windowinfo focused` / `toggle` | Info popup for the focused window (`toggle` closes if open).   |
| `nsh windowinfo pick`               | Click a window to inspect (Esc cancels); `p` in the popup too. |
| `nsh windowinfo close`              | Close the popup.                                               |

### powermenu

| Call                   |                                                                        |
| ---------------------- | ---------------------------------------------------------------------- |
| `nsh powermenu open`   | Power menu: lock, suspend, log out, reboot, shut down (`[powermenu]`). |
| `nsh powermenu toggle` | Open, or close if open.                                                |
| `nsh powermenu close`  | Close it.                                                              |

### audio · brightness · osd

| Call                                            |                                                                                                          |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| `nsh audio up <step>` / `down <step>`           | Output volume ± step %.                                                                                  |
| `nsh audio mute` / `micMute`                    | Toggle output / input mute.                                                                              |
| `nsh brightness up <step>` / `down <step>`      | Focused output's brightness: DDC/CI for external monitors, the backlight (via logind) for laptop panels. |
| `nsh osd show <volume\|mic\|brightness> <0..1>` | Show the OSD.                                                                                            |

### idle · lock · polkit

| Call                                        |                                                                            |
| ------------------------------------------- | -------------------------------------------------------------------------- |
| `nsh idle inhibit <bool>` / `toggleInhibit` | Keep the screen awake (the bar's coffee cup).                              |
| `nsh idle status` →                         | Stage, inhibitors.                                                         |
| `nsh shortcuts toggleInhibit`               | Mirror the compositor's shortcuts passthrough toggle (the bar's keyboard). |
| `nsh shortcuts status` →                    | `inhibited` / `not inhibited` for the focused window.                      |
| `nsh lock lock` →                           | Lock now (refuses, with a notification, without PAM config).               |
| `nsh lock isLocked` →                       | `true` / `false`.                                                          |
| `nsh polkit mock` →                         | Open a fake request (mock mode only; password `test`).                     |
| `nsh polkit isOpen` → / `state` →           | Agent state.                                                               |

### privacy

| Call                                         |                                                                      |
| -------------------------------------------- | -------------------------------------------------------------------- |
| `nsh privacy toggleMic` / `mic <bool>`       | Keep every microphone muted (soft block).                            |
| `nsh privacy toggleCamera` / `camera <bool>` | Switch WirePlumber's cameras off (soft block; restarts WirePlumber). |
| `nsh privacy status` →                       | `{mic, camera, micBlocked, cameraBlocked, apps}`.                    |

### gamma (night light)

| Call                                   |                                                                                     |
| -------------------------------------- | ----------------------------------------------------------------------------------- |
| `nsh gamma mode <auto\|manual\|off>` → | Set the mode.                                                                       |
| `nsh gamma temp <kelvin>` →            | Manual temperature.                                                                 |
| `nsh gamma toggle` →                   | On/off.                                                                             |
| `nsh gamma status` →                   | Mode, temperature, the temperature last applied, and why the compositor refused it. |

### theme · wallpaper

| Call                                                      |                                        |
| --------------------------------------------------------- | -------------------------------------- |
| `nsh theme set <name>` → / `list` → / `current` →         | Named themes.                          |
| `nsh theme fromWallpaper <bool>` →                        | Colours from the wallpaper (matugen).  |
| `nsh theme reload`                                        | Re-read theme files.                   |
| `nsh wallpaper toggleCarousel`                            | The picker.                            |
| `nsh wallpaper set <path>` → / `setFor <output> <path>` → | Set it (all outputs / one).            |
| `nsh wallpaper next` → / `random` →                       | Next / random from `[wallpaper] dirs`. |
| `nsh wallpaper get` → / `list` →                          | Current per output / all images.       |

### outputs (monitor profiles)

| Call                                     |                                                                               |
| ---------------------------------------- | ----------------------------------------------------------------------------- |
| `nsh outputs toggle`                     | The switcher (`i`/`c` rename, `n` save, `e` edit, `dd` delete, `I` identify). |
| `nsh outputs apply <name>` → / `cycle` → | Apply a profile / the next one that fits.                                     |
| `nsh outputs save <name>` →              | Save the live layout.                                                         |
| `nsh outputs identify`                   | Show each screen's number (colours match the switcher).                       |
| `nsh outputs list` →                     | Profiles and the current layout.                                              |

### network-ish services

| Call                                   |                                                                          |
| -------------------------------------- | ------------------------------------------------------------------------ |
| `nsh tailscale up` / `down` / `toggle` | Needs `sudo tailscale set --operator=$USER` once.                        |
| `nsh tailscale status` →               | Tailnet, this device, online peers.                                      |
| `nsh vpn connect <target>`             | Proton VPN: `""` fastest, a country code (`CH`), or a server (`CH#242`). |
| `nsh vpn disconnect` / `toggle`        |                                                                          |
| `nsh vpn status` →                     | CLI present, connection, pins, last error.                               |

### clipboard · updates · weather · location · ai · demo

| Call                                        |                                                                            |
| ------------------------------------------- | -------------------------------------------------------------------------- |
| `nsh clipboard toggle`                      | Clipboard history in the launcher.                                         |
| `nsh clipboard clear` / `pause <bool>`      | Wipe history / stop recording.                                             |
| `nsh updates check` / `run`                 | Check now / run `[updates] command` in a terminal.                         |
| `nsh updates status` →                      | Pending pacman, AUR and mise updates.                                      |
| `nsh updates info <repo\|aur\|mise> <name>` | Details popup (`yay -Sii` / `mise tool`); `closeInfo` closes it.           |
| `nsh weather refresh` / `get` →             | Weather now / the cached forecast.                                         |
| `nsh location refresh` / `get` →            | Location for weather, night light and the clock.                           |
| `nsh location set <place>` →                | Use a place by name (first geocoding match; `Paris, France`) until `auto`. |
| `nsh location auto`                         | Back to config / IP location.                                              |
| `nsh ai refresh` / `summary` →              | AI quotas and Claude Code usage.                                           |
| `nsh ai defaultAgent` / `setDefault <id>` → | The default agent (`""` clears).                                           |
| `nsh ai defaultCommand` / `openDefault` →   | Its `[ai.agents]` command; open it in a terminal.                          |
| `nsh demo toggle` / `open` / `close`        | The reference surface (dev).                                               |

## Helpers

Scripts in `helpers/` (bash or stdlib python, each documents itself at the
top) are what the shell runs; they also work by hand, e.g.
`helpers/nsh-net status`, `helpers/nsh-procs once`, `helpers/nsh-updates check`,
`helpers/nsh-outputs list`, `helpers/nsh-scrollshot "X,Y WxH" out.png`.
