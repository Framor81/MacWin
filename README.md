<div align="center">

# MacWin

**Play the Windows-only Steam games you own on an Apple Silicon Mac.**<br>
Free and open source. No virtual machine, no Windows license.

[![Tests](https://github.com/Framor81/MacWin/actions/workflows/ci.yml/badge.svg)](https://github.com/Framor81/MacWin/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Framor81/MacWin?label=release)](https://github.com/Framor81/MacWin/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Downloads](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFramor81%2FMacWin%2Fbadges%2Fbadges%2Fdownloads.json)](https://github.com/Framor81/MacWin/releases)

### [⬇ Download MacWin](https://github.com/Framor81/MacWin/releases/latest/download/MacWin.zip)

<sub>Beta · Apple Silicon Mac · macOS 14 or later · about 5 GB free</sub>

<img src="docs/media/macwin-library.jpg" alt="MacWin's Library: Lethal Company, MECCHA CHAMELEON, PEAK, Phasmophobia, Raft and The Binding of Isaac" width="720">

</div>

## Set up in 5 minutes

<img src="docs/media/readme-setup.jpg" alt="MacWin's Setup checklist with every step done: Rosetta 2, Windows engine, Windows Steam, Sign in to Steam" width="380" align="right">

1. **Download** [MacWin.zip](https://github.com/Framor81/MacWin/releases/latest/download/MacWin.zip), unzip it, and drag **MacWin** to **Applications**.
2. **Open it.** The first time, macOS blocks it. Go to **System Settings → Privacy & Security** and click **Open Anyway**. ([Why?](#good-to-know))
3. **Click Set Up.** MacWin installs everything it needs and opens Windows Steam.
4. **Sign in to Steam** with your own account, in Steam's own window.
5. **Install a game** in Steam, then click **Play** in MacWin.

Stuck? See the [setup guide](docs/setup.md).

<br clear="right">

## Games

| ✅ Tested and working | |
| --- | --- |
| The Binding of Isaac: Repentance | Workshop mods work |
| PEAK · Raft · Lethal Company | Co-op and voice chat work |
| Phasmophobia | Ghost voice recognition works |
| MECCHA CHAMELEON | |

Every other game in your Steam library shows up too, marked **Untested**. Click Play to try it. If it doesn't start, open **Game Settings**, pick a different program or graphics mode, and share what worked so everyone gets it. [How to add a game](docs/add-a-game.md).

Thinking of buying a game? **Will It Run?** in MacWin's sidebar checks any Steam game first. Want a game supported? [Suggest it](https://github.com/Framor81/MacWin/issues/new?template=game_request.yml), or upvote [an existing request](https://github.com/Framor81/MacWin/issues?q=is%3Aissue+is%3Aopen+label%3Agame-request+sort%3Areactions-%2B1-desc). Questions and ideas go in [Discussions](https://github.com/Framor81/MacWin/discussions).

<img src="docs/media/readme-game-settings.jpg" alt="Game Settings for Lethal Company: program, graphics, launch options, Retina, Steam overlay, frame rate" width="420">

## Good to know

| | |
| --- | --- |
| **Not notarized** | Notarizing needs Apple's paid developer program, so macOS asks you to approve MacWin once. The source is all here, and you can [build it yourself](.github/CONTRIBUTING.md#building). |
| **Anti-cheat** | Games with anti-cheat (Easy Anti-Cheat, BattlEye, Vanguard) almost never run. MacWin labels them **Anti-cheat** in your Library. |
| **Speed** | A bit slower than on Windows, and new games can stutter at first. The games above all play smoothly on an M4. |
| **Controllers** | Keyboard and mouse are tested. **Settings → Controller check** helps you pair a controller and test it; controllers in games aren't tested yet. |
| **Private** | No accounts or tracking. MacWin never sees your Steam password, and only goes online for setup, updates and your Will It Run? searches. |
| **Your files** | Uninstall can keep your games and saves, and anything removed goes to the Trash. |

## Credits

MacWin is a small launcher. The hard work is done by these projects:

- **[Wine](https://www.winehq.org)**, by the Wine project and its contributors, which runs Windows programs on macOS. LGPL.
- **[Sikarugir](https://github.com/Sikarugir-App/Sikarugir)**, which packages Wine into a Mac app. MacWin downloads Sikarugir's Wine engine and wrapper template from its official GitHub during setup.
- **D3DMetal**, from Apple's [Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/), plus **[DXMT](https://github.com/3Shain/dxmt)** and **[DXVK](https://github.com/doitsujin/dxvk)**, which translate DirectX graphics to Metal.
- **Rosetta 2**, from Apple, which runs Intel code on Apple Silicon.
- **[AreWeAntiCheatYet](https://areweanticheatyet.com)**, whose list of games with anti-cheat (MIT licensed) powers Will It Run?.

MacWin doesn't include or host any of them; each keeps its own license. Thanks to everyone who builds them.

## More

[Setup guide](docs/setup.md) · [Add a game](docs/add-a-game.md) · [Release notes](docs/releases/README.md) · [Contributing](.github/CONTRIBUTING.md) · [How it works](docs/architecture.md)

<sub>MacWin is a launcher: it includes no games and gets around no copy protection. Games run in the official Windows Steam client, signed in to your own account, and you need to own them. MIT licensed. Steam is a trademark of Valve Corporation; game names and art belong to their owners. Not affiliated with Valve, Apple, the Wine project, Sikarugir or any game publisher.</sub>
