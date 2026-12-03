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
| The Binding of Isaac: Repentance | ✅ Plays, Workshop mods included (tested on an M4 Mac) |
| MECCHA CHAMELEON | ✅ Runs through D3DMetal (tested on an M4 Mac) |

Early alpha. Tried it? [Report your result](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml), working or not.

## Quick start

```sh
pipx install https://github.com/Framor81/MacWin/releases/download/v0.1.0a4/macwin-0.1.0a4-py3-none-any.whl
```

Install [Sikarugir](https://github.com/Sikarugir-App/Sikarugir) and open Sikarugir Creator once so it downloads its template and engine. Then:

```sh
macwin setup                  # wrapper + Windows Steam, about 4 minutes; sign in when Steam asks
macwin launch run repentance  # after installing the game in Steam
```

Details and troubleshooting: [setup guide](docs/isaac-setup.md).

## How it works

```mermaid
flowchart LR
    A[macwin] --> B[Sikarugir<br/>Wine + Rosetta 2] --> C[Windows Steam] --> D[Your game]
```

MacWin finds your wrapper, checks the game is installed, builds the launch command, and logs the run. Each game's quirks live in a [JSON profile](src/macwin/data/profiles), and any fix it applies can be undone.

- No telemetry, and it never sees your Steam password: you sign in in Steam's own window
- Its only download is Steam's installer, from Valve, when you run `macwin setup`
- No game files, Wine, or proprietary DLLs bundled
- Zero dependencies: plain standard-library Python

## Links

[Setup guide](docs/isaac-setup.md) · [Trial log](docs/trial-log.md) · [Architecture](docs/architecture.md) · [Contributing](CONTRIBUTING.md) · [Release notes](docs/releases/v0.1.0a4.md)

## Legal

MacWin is a launcher. It does not include, download or share any game, ROM, crack or way around copy protection. Every game runs through the official Windows Steam client, signed in with your own Steam account, and you must own each game on that account. Don't share your wrapper, prefix or game files.

MIT licensed; Wine, Sikarugir and the graphics layers keep their own licenses. Steam is a trademark of Valve Corporation. Not affiliated with or endorsed by Valve, Apple, Sikarugir or any game publisher.
