<div align="center">

# neoshell

[![GitHub Release](https://img.shields.io/github/v/release/kjmcnamara1/neoshell?style=for-the-badge&logo=github)](https://github.com/kjmcnamara1/neoshell/releases/latest)
[![AUR Version](https://img.shields.io/aur/version/neoshell?style=for-the-badge&logo=archlinux)](https://aur.archlinux.org/packages/neoshell)
[![License](https://img.shields.io/badge/license-MIT-blue?style=for-the-badge)](LICENSE)

![niri · umbriel](https://img.shields.io/badge/niri%20%C2%B7%20umbriel-compositor-blue?style=for-the-badge)
![Quickshell Qt6](https://img.shields.io/badge/Quickshell-Qt6-41cd52?style=for-the-badge&logo=qt)
![Status Personal project](https://img.shields.io/badge/status-personal%20project-orange?style=for-the-badge)

**A keyboard-first desktop shell for [niri](https://github.com/YaLTeR/niri): a frosted-glass bar, vim keys on every surface, and everything scriptable as `nsh`.**

Built with [Quickshell](https://quickshell.org) and Qt 6, replacing Dux Modular Shell (DMS) module by module.

![neoshell: the System Update popup, a header button selected, then j/k through the package list](docs/demo/updates-popup.gif)

</div>

> [!NOTE]
> A personal project, built against niri 26.04 / quickshell 0.3.2 on Arch (Qt 6.12), also
> running on umbriel. Lock, idle, polkit, notifications, clipboard and wallpaper modules ship
> **disabled** by default: they conflict with another shell owning those services (DMS).
> The greeter is not installed by default.

## Why neoshell

- **Keyboard-first.** Every surface is vim-navigable: `j`/`k`, `h`/`l`, counts, `gg`/`G`,
  `Ctrl+d`/`Ctrl+u`, `Esc`/`q` to close, and a hint line that lists the live key bindings.
  Text fields open in INSERT, `Esc` goes to NORMAL.
- **Good looks.** A frosted-glass bar and popups (compositor blur behind the glass), a
  consistent theme everywhere, and animations you can turn off with one option.
- **Scriptable.** Every surface is callable: `nsh bar popup updates`, `nsh osd show …`,
  `nsh shell themeGet name`, `nsh updates check`. The same IPC backs keybinds, scripts
  and the bar.
- **Light.** QML on Quickshell, helper scripts in bash and stdlib python: no compiled code.

## Features

**The bar**

- Full-width frosted-glass bar: logo, workspace pills, window title, clock (opens the
  calendar), weather, media (cava visualiser, seek/volume/output), tray, AI quotas,
  CPU/memory with a process monitor, network (details, Wi-Fi join, speed test, QR),
  Bluetooth, Tailscale, Proton VPN, battery with power profiles, audio, system update,
  power menu
- Popups are keyboard-driven and mouse-friendly: `h`/`l` move between header controls,
  `j`/`k` through the list, `Enter` activates

**Launcher**

- Apps, spotlight, windows, clipboard, calculator, files, keys, colours, unicode and the
  power menu, with per-mode toggle and in-place mode switch, fuzzy search and frecency ranking

**The rest of the desktop**

- Notifications with a centre and reminders, OSD, wallpaper and theming (matugen), Omasnap-style
  screenshots with a colour picker, monitor profiles (`nsh outputs`), idle/lock, a greetd
  greeter, clipboard history and a polkit agent

**Everything as a command**

- `nsh <target> <fn> [args]` for the whole shell; `nsh doctor` checks your setup, `nsh config
check|edit|path` the TOML config, `nsh install user` a systemd user unit

## Install (Arch)

```sh
yay -S neoshell                          # AUR; installs to /usr/share/neoshell, `nsh` on PATH
nsh doctor                               # required and optional packages, config, session
systemctl --user enable --now neoshell   # or start /usr/bin/qs -p /usr/share/neoshell/shell/shell.qml -n
```

Include `/usr/share/neoshell/niri/layer-rules.kdl` from your niri config for blur behind the
glass (umbriel: the equivalent layer rule in its config). On umbriel, `$NIRI_SOCKET` unset
switches the shell to `umbriel subscribe` / `umbriel msg`.

Greeter: `nsh greeter install [niri|umbriel] --dry-run`, then without `--dry-run` (the greeter
runs in umbriel when it is installed, else niri).

## Configuration

`~/.config/neoshell/config.toml` over `shell/config/defaults.toml`: every option is documented
in `docs/config.md` (generated). Runtime choices (theme, output profile, …) live in
`~/.local/state/neoshell/state.json`. TOML only; the shell validates it and shows a banner
instead of dying on a bad key.

## Documentation

- Design and decisions: `docs/superpowers/specs/2026-12-03-neoshell-design.md`
- Config reference: `docs/config.md`
- CLI and IPC: `docs/cli.md`

## Development

- `mise trust && mise install`, then `mise run check` (lint + typecheck + tests + niri
  validation) and `mise run run` (stop the packaged instance first). `mise run nested` for a
  nested niri session.
- Commits: Conventional Commits (enforced by a `commit-msg` hook). Changes: `CHANGELOG.md`.
- Release: `mise run release x.y.z` (tag, GitHub release, AUR via `.github/workflows/aur.yml`).

`helpers/aiquotas/` is vendored MIT code from agneswd/dms-ai-quotas (see its `VENDORED.md`).

## License

Licensed MIT, see `LICENSE`.
