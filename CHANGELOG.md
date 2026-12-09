# Changelog

Notable changes to neoshell. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and versions follow [Semantic Versioning](https://semver.org/). Add entries under `[Unreleased]` with
the change; `mise run release x.y.z` stamps the section and uses it as the GitHub release notes.

## [Unreleased]

### Added

- Commit messages must be [Conventional Commits](https://www.conventionalcommits.org): `mise install`
  sets up a `commit-msg` hook that rejects anything else.
- This changelog. `mise run release` refuses to release while `[Unreleased]` is empty.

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

[Unreleased]: https://github.com/kjmcnamara1/neoshell/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/kjmcnamara1/neoshell/releases/tag/v0.1.0
