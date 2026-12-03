<div align="center">

# MacWin

**Play Windows-only Steam games you own on an Apple Silicon Mac. Free, open source, no VM.**

[![Tests](https://github.com/Framor81/MacWin/actions/workflows/ci.yml/badge.svg)](https://github.com/Framor81/MacWin/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Framor81/MacWin?include_prereleases&label=release)](https://github.com/Framor81/MacWin/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

</div>

MacWin is a small CLI that launches your Windows Steam games through the free [Sikarugir](https://github.com/Sikarugir-App/Sikarugir) Wine wrapper and the real Windows Steam client. You sign in to your own account and play the copy you bought.

<!-- Screenshot or GIF of the game running: docs/media/isaac-on-mac.png -->

| Game | Status |
| --- | --- |
| The Binding of Isaac: Repentance | ✅ Launches (tested on an M4 Mac) |
| MECCHA CHAMELEON | 🧪 Graphics now load through D3DMetal; gameplay not yet tested ([trial log](docs/trial-log.md)) |

Early alpha. Tried it? [Report your result](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml), working or not.

## Quick start

```sh
pipx install https://github.com/Framor81/MacWin/releases/download/v0.1.0a1/macwin-0.1.0a1-py3-none-any.whl
```

Set up Sikarugir and Windows Steam once with the [setup guide](docs/isaac-setup.md), then:

```sh
macwin prefix attach-sikarugir steam-main --wrapper "$HOME/Applications/Sikarugir/MacWin.app"
macwin doctor
macwin launch run repentance
```

## How it works

```mermaid
flowchart LR
    A[macwin] --> B[Sikarugir<br/>Wine + Rosetta 2] --> C[Windows Steam] --> D[Your game]
```

MacWin finds your wrapper, checks the game is installed, builds the launch command, and logs the run. Each game's quirks live in a [JSON profile](src/macgamebridge/data/profiles), and any fix it applies can be undone.

- No telemetry, and it never sees your Steam password
- No game files, Wine, or proprietary DLLs bundled
- Zero dependencies: plain standard-library Python

## Links

[Setup guide](docs/isaac-setup.md) · [Trial log](docs/trial-log.md) · [Architecture](docs/architecture.md) · [Contributing](CONTRIBUTING.md) · [Release notes](docs/releases/v0.1.0a1.md)

Not affiliated with Nicalis, Valve, Apple, or Sikarugir. MIT licensed; games and third-party tools keep their own terms. Don't share your wrapper, prefix, or game files.
