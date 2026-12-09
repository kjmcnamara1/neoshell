# neoshell

A [Quickshell](https://quickshell.org) desktop shell for the [niri](https://github.com/YaLTeR/niri)
compositor: frosted-glass bar (calendar, weather, media, system, network, Bluetooth,
Tailscale, Proton VPN, battery and update popups), launcher (apps, spotlight, power menu, …),
notifications with reminders, OSD, wallpaper/theming, Omasnap-style screenshots + colour
picker, monitor profiles, idle/lock and a greetd greeter. Every surface is
callable as `nsh <target> <fn>` and fully keyboard-driven (vim keys).

Status: personal project, built against niri 26.04 / quickshell 0.3.2 on Arch. Lock, idle,
polkit, notifications, clipboard and wallpaper modules ship **disabled** (they conflict with
another shell owning those services). The greeter is not installed by default.

## Install (Arch)

```sh
yay -S neoshell                          # AUR; installs to /usr/share/neoshell, `nsh` on PATH
nsh doctor                               # required and optional packages, config, session
systemctl --user enable --now neoshell   # or start /usr/bin/qs -p /usr/share/neoshell/shell/shell.qml -n
```

Include `/usr/share/neoshell/niri/layer-rules.kdl` from your niri config for blur behind the
glass. Greeter: `nsh greeter install [niri|umbriel] --dry-run`, then without
`--dry-run` (the greeter runs in umbriel when it is installed, else niri).

## Development

- Design and decisions: `docs/superpowers/specs/2026-12-03-neoshell-design.md`
- Contributor/agent notes: `AGENTS.md`
- Dev: `mise trust && mise install`, then `mise run check`, `mise run run` (stop the packaged
  instance first). Commits: Conventional Commits (enforced by a `commit-msg` hook). Changes: `CHANGELOG.md`.
  Release: `mise run release x.y.z` (tag, GitHub release, AUR via `.github/workflows/aur.yml`)
- Config: `~/.config/neoshell/config.toml` (every option: `docs/config.md`, generated from `shell/config/defaults.toml`)
- CLI and IPC: `docs/cli.md` (every `nsh` subcommand and IPC function)

## [Unreleased]

### Added

- System Update popup: while a header button is selected, no package row is
  highlighted as well. (fix)

### Demo GIFs

![System Update popup - header button selected, no row highlighted](docs/demo/update-popup-header-selected.gif)
![System Update popup - navigating with j/k keys](docs/demo/update-popup-navigate.gif)

For detailed demo GIFs showing the system update popup behavior, see `docs/demo/`.

`helpers/aiquotas/` is vendored MIT code from agneswd/dms-ai-quotas (see its `VENDORED.md`).
Licensed MIT, see `LICENSE`.
