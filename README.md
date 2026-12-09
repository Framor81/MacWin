<div align="center">

# MacWin

**Play the Windows-only Steam games you own on an Apple Silicon Mac. Free, open source, no VM.**

[![Tests](https://github.com/Framor81/MacWin/actions/workflows/ci.yml/badge.svg)](https://github.com/Framor81/MacWin/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Framor81/MacWin?label=release)](https://github.com/Framor81/MacWin/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

<img src="docs/media/macwin-library.jpg" alt="MacWin's Library showing MECCHA CHAMELEON, PEAK, Phasmophobia, Raft and The Binding of Isaac" width="800">

</div>

MacWin sets up the real Windows Steam client on your Mac with the free [Sikarugir](https://github.com/Sikarugir-App/Sikarugir) Wine wrapper, then starts each game with the settings it needs. You sign in with your own Steam account and play the games you bought.

| Game | Status |
| --- | --- |
| The Binding of Isaac: Repentance | ✅ Plays, Workshop mods included |
| MECCHA CHAMELEON | ✅ Plays |
| PEAK | ✅ Plays, co-op voice chat included |
| Raft | ✅ Plays in fullscreen, co-op voice chat included |
| Phasmophobia | ✅ Plays, ghost voice recognition included |
| Lethal Company | ✅ Plays |

Tested on an Apple M4 Mac, and MECCHA CHAMELEON on a second Mac too. Every other game in your Windows Steam library shows up too, marked **Untested**. Tried one? [Report your result](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml), working or not.

## What to expect

MacWin is in **beta**: it works well for the games above, but it's young and has been tested on few Macs. Before you start:

- **Apple Silicon only.** Needs an M-series Mac with macOS 14 or later (games were tested on macOS 15 and later) and about 5 GB free for setup, plus room for your games. Intel Macs aren't supported.
- **Not notarized yet.** Apple notarizes apps from developers in its paid developer program ($99 a year) after an automated malware scan. MacWin isn't in that program yet, so it's only signed locally (an "ad-hoc" signature) and macOS warns that it can't check it. You approve it once in **Privacy & Security → Open Anyway**. The [source](Sources) is all here, the zip's SHA-256 is listed on each release, and you can [build it yourself](CONTRIBUTING.md#building) with `make app`. Notarizing is planned for 1.0.
- **Anti-cheat games mostly won't run.** Games that use kernel-level anti-cheat (Easy Anti-Cheat or BattlEye in most modes, Vanguard, Ricochet and the like) refuse to start under Wine or get you kicked. MacWin doesn't try to get around them.
- **Expect some loss of speed.** Windows code runs through Rosetta 2 and DirectX through Apple's D3DMetal, so games run slower than they would natively, and the first minutes of a new game can stutter while graphics are prepared. The games above are all comfortably playable on an M4.
- **Untested games are a coin flip.** Every game in your library shows up, but only the ones above are tested. Many others work, some need a different graphics layer, and some won't run at all. The [tutorial](docs/add-a-game.md) shows what to try.
- **Controllers aren't tested yet.** Keyboard and mouse are. If you try a controller, please [report how it went](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml).
- **It depends on Sikarugir.** Setup downloads a tested Wine engine and wrapper template from Sikarugir's official GitHub. If Sikarugir removes those files, a new setup stops with a clear message until MacWin moves to newer ones; a setup you already have keeps working. (MacWin can't host its own copy: Sikarugir's launcher has no license that allows it, and the template includes Apple's D3DMetal.)
- **Your files are safe to leave.** Fresh Setup downloads the new files before it removes anything, and Uninstall can keep your Steam games, saves and workshop items in `~/MacWin Steam Games`. Setting MacWin up again puts them back. Everything else goes to the Trash, not straight to deletion.

## Get started

<img src="docs/media/macwin-setup.gif" alt="MacWin setup, sped up: download the Wine engine, Set Up builds Windows Steam, Steam updates itself, then you sign in with your own Steam account" width="640">

1. [Download MacWin](https://github.com/Framor81/MacWin/releases/latest/download/MacWin.zip) (about 1.5 MB), unzip it and drag it to Applications. ([All releases](https://github.com/Framor81/MacWin/releases))
2. Open it. MacWin isn't notarized yet ([why](#what-to-expect)), so macOS asks once: click **Done**, then **System Settings → Privacy & Security → Open Anyway**.
3. In **Setup**, click **Install Rosetta** (if asked) and **Download** next to Sikarugir; MacWin gets the right Wine engine from Sikarugir's official GitHub, nothing to pick yourself. Then click **Set Up**. About a minute later Windows Steam opens; it updates itself, then asks you to sign in.
4. Install your games in Windows Steam and click **Play** in MacWin's **Library**.

To update later, open **Settings** in the sidebar (⌘,) and click **Check for Updates…**; release notes are there too. MacWin installs the new version itself; your settings, games and Windows Steam stay as they are.

Needs an Apple Silicon Mac with macOS 14 or later. More detail and troubleshooting: [setup guide](docs/isaac-setup.md).

## How it works

```mermaid
flowchart LR
    A[MacWin] --> B[Sikarugir<br/>Wine + Rosetta 2] --> C[Windows Steam] --> D[Your game]
```

Each supported game has a small [JSON profile](profiles) that says what it needs: the graphics layer (D3DMetal, DXMT or DXVK), how to start it, and any fixes, all of which can be undone. Adding a game needs no coding and no file editing: pick its settings in **Game Settings** and share them in one click. See the [tutorial: add a game and change its settings](docs/add-a-game.md).

- **Private:** no accounts or telemetry. You sign in in Steam's own window, so MacWin never sees your password. It only goes online to download Sikarugir's Wine engine and template (Sikarugir's GitHub) and Steam's installer (Valve) during setup, and to check for updates when you ask.
- **Small:** a native app under 4 MB. Wrappers are cloned rather than copied, so they take less disk.
- **Clean:** ships no game files, Wine builds or proprietary DLLs.

Prefer Terminal? The app includes the `macwin` command:

```sh
alias macwin=/Applications/MacWin.app/Contents/Helpers/macwin
macwin list
```

## Links

[Setup guide](docs/isaac-setup.md) · [Tutorial: add a game and change settings](docs/add-a-game.md) · [Trial log](docs/trial-log.md) · [Contributing](CONTRIBUTING.md) · [Release notes](docs/releases/README.md)

## What's new in 0.2.8

- **Diagnose** a game and copy the results for Discord
- **Repair** shows each check and fixes the Wine engine too
- **Fresh Setup** and **Uninstall** in Settings, keeping your games
- MECCHA CHAMELEON's "DirectX 12 is not supported" fixed

[Full 0.2.8 notes](docs/releases/v0.2.8.md) · [All release notes](docs/releases/README.md)

## Legal

MacWin is a launcher. It does not include, download or share any game, ROM, crack or way around copy protection. Every game runs through the official Windows Steam client, signed in with your own Steam account, and you must own each game on that account.

MIT licensed; Wine, Sikarugir and the graphics layers keep their own licenses. Steam is a trademark of Valve Corporation; game names and artwork belong to their owners. Not affiliated with or endorsed by Valve, Apple, Sikarugir or any game publisher.
