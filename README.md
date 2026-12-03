<div align="center">

# MacWin

**Play the Windows-only Steam games you own on an Apple Silicon Mac. Free, open source, no VM.**

[![Tests](https://github.com/Framor81/MacWin/actions/workflows/ci.yml/badge.svg)](https://github.com/Framor81/MacWin/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Framor81/MacWin?include_prereleases&label=release)](https://github.com/Framor81/MacWin/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

<img src="docs/media/macwin-library.jpg" alt="MacWin's library with MECCHA CHAMELEON and The Binding of Isaac" width="800">

</div>

MacWin is a small Mac app that sets up the real Windows Steam client on your Mac, using the free [Sikarugir](https://github.com/Sikarugir-App/Sikarugir) Wine wrapper, and launches your games with the settings each one needs. You sign in with your own Steam account and play the copies you bought.

| Game | Status |
| --- | --- |
| The Binding of Isaac: Repentance | ✅ Plays, Workshop mods included (tested on an M4 Mac) |
| MECCHA CHAMELEON | ✅ Runs through D3DMetal (tested on an M4 Mac) |
| PEAK | ✅ Plays, voice chat included (tested on an M4 Mac) |
| Raft | ✅ Plays, voice chat included (tested on an M4 Mac) |
| Phasmophobia | ✅ Plays, ghost voice recognition included (tested on an M4 Mac) |

Any other game in your Windows Steam library shows up too, marked **Untested**. Tried one? [Report your result](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml), working or not.

## Get started

1. [Download MacWin](https://github.com/Framor81/MacWin/releases/latest) (under 1 MB), unzip it and drag **MacWin** to Applications.
2. Open it. macOS says it can't verify the developer, because MacWin isn't notarized yet. Click **Done**, then open **System Settings → Privacy & Security** and click **Open Anyway**. This happens once.
3. In **Setup**, follow the checklist: install Sikarugir and open it once, then click **Set Up**. About 5 minutes later, Windows Steam asks you to sign in.
4. Install your games in Windows Steam, then click **Play** in MacWin's **Library**.

Needs an Apple Silicon Mac with macOS 14 or later. Details and troubleshooting: [setup guide](docs/isaac-setup.md).

## How it works

```mermaid
flowchart LR
    A[MacWin] --> B[Sikarugir<br/>Wine + Rosetta 2] --> C[Windows Steam] --> D[Your game]
```

MacWin builds the Sikarugir wrapper, installs Windows Steam in it, and starts each game with what its [JSON profile](profiles) asks for: the right graphics layer (D3DMetal, DXMT or DXVK), launch options and any fixes, all of which can be undone. Play waits until Steam is signed in.

- **Private:** no accounts, analytics or telemetry. You sign in in Steam's own window, so MacWin never sees your password. Its only download is Steam's installer, from Valve, during setup.
- **Small:** a 2 MB native app with no dependencies. Wrappers are cloned, not copied, so the Sikarugir template takes no extra disk.
- **Bundles nothing it shouldn't:** no game files, Wine builds or proprietary DLLs.

Prefer Terminal? The app includes the `macwin` command:

```sh
echo "alias macwin=/Applications/MacWin.app/Contents/Helpers/macwin" >> ~/.zshrc
# then, in a new Terminal window:
macwin setup && macwin launch run repentance
```

## Links

[Setup guide](docs/isaac-setup.md) · [Add a game](docs/profile-schema.md) · [Trial log](docs/trial-log.md) · [Contributing](CONTRIBUTING.md) · [Release notes](docs/releases/v0.2.1.md)

## Legal

MacWin is a launcher. It does not include, download or share any game, ROM, crack or way around copy protection. Every game runs through the official Windows Steam client, signed in with your own Steam account, and you must own each game on that account. Don't share your wrapper, prefix or game files.

MIT licensed; Wine, Sikarugir and the graphics layers keep their own licenses. Steam is a trademark of Valve Corporation; game names and artwork belong to their owners. Not affiliated with or endorsed by Valve, Apple, Sikarugir or any game publisher.
