<div align="center">

# MacWin

**Play Windows-only Steam games you own on a Mac. Free, open source, no Windows VM.**

[![Tests](https://github.com/Framor81/MacWin/actions/workflows/ci.yml/badge.svg)](https://github.com/Framor81/MacWin/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Framor81/MacWin?include_prereleases&label=release)](https://github.com/Framor81/MacWin/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Python 3.10+](https://img.shields.io/badge/python-3.10%2B-blue.svg)
![Runtime dependencies: 0](https://img.shields.io/badge/runtime%20dependencies-0-brightgreen.svg)

</div>

MacWin is a small command-line launcher that gets The Binding of Isaac: Repentance, a Windows-only Steam game, running on Apple Silicon. It drives the free [Sikarugir](https://github.com/Sikarugir-App/Sikarugir) Wine wrapper and the real Windows Steam client, so you sign in to your own account and play the copy you already bought.

<!-- Add a screenshot or short GIF of the game running here, e.g. docs/media/isaac-on-mac.png -->

> [!NOTE]
> **This is an early alpha, and the claims here are deliberately narrow.** One game is confirmed, on one Mac (Apple M4, last tested July 22, 2026). If you try it on yours, a two-minute [compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml) is the most useful contribution there is.

## What works today

| Game | Status | Evidence |
| --- | --- | --- |
| The Binding of Isaac: Repentance | Launches on the test Mac | Opened on one Apple M4 Mac with Sikarugir and Rosetta 2. Disabling mods helped after a later crash. |
| MECCHA CHAMELEON | Not working yet | The game expects a Windows graphics card with Direct3D support, and none of the free translation layers tried so far satisfy it on Apple Silicon. A workaround is still being investigated; see the [trial log](docs/trial-log.md). |

Not yet tested: Repentance+, online co-op, REPENTOGON, Intel Macs, external Steam libraries, and arbitrary Workshop mods. Unit tests and CI check the tool, not gameplay.

## Quick start

You need an Apple Silicon Mac, Python 3.10 or later, and a Steam account that owns the game. Sikarugir currently lists macOS 14.6 or later.

**1. Install MacWin**

```sh
brew install pipx
```

```sh
pipx install https://github.com/Framor81/MacWin/releases/download/v0.1.0a1/macwin-0.1.0a1-py3-none-any.whl
```

No pipx? A plain virtual environment works too:

```sh
python3 -m venv ~/.local/share/macwin/venv && ~/.local/share/macwin/venv/bin/pip install https://github.com/Framor81/MacWin/releases/download/v0.1.0a1/macwin-0.1.0a1-py3-none-any.whl
```

With the virtual environment, run `source ~/.local/share/macwin/venv/bin/activate` in each new Terminal before using `macwin`.

**2. Create your wrapper and install Windows Steam** (about 15 minutes, once)

Follow the [Isaac setup guide](docs/isaac-setup.md). You create a Sikarugir wrapper, install Windows Steam inside it, sign in, and download the game. This part is manual in the alpha.

**3. Attach and play**

```sh
macwin prefix attach-sikarugir steam-main --wrapper "$HOME/Applications/Sikarugir/MacWin.app"
```

```sh
macwin doctor
```

```sh
macwin launch run repentance
```

If Steam or Wine gets stuck, `macwin launch stop` closes everything in the wrapper so you can launch again.

## What it does for you

`macwin doctor` checks the machine before you spend time on setup:

```text
$ macwin doctor
System doctor
=============
macOS: info (15.7.3)
CPU: info (arm64)
Rosetta: ok (installed)
open: ok (macOS app launcher found)
Runner: ok (Sikarugir preferred; detected Sikarugir, Wine)
Steam: ok (1 likely root found)
```

`macwin launch dry-run` prints the exact command it would run, and changes nothing:

```text
$ macwin launch dry-run repentance
Dry-run launch: The Binding of Isaac: Repentance
================================================
Profile id: repentance
Prefix: ~/Applications/Sikarugir/MacWin.app/Contents/SharedSupport/prefix
Prefix ready: yes
Runner: Sikarugir
Steam app installed: yes

Command:
WINEPREFIX=... wine '.../Program Files (x86)/Steam/steam.exe' -applaunch 250900
Log path: ~/Library/Logs/MacWin/repentance/latest.log
```

It also gives you:

- **Per-game profiles.** Each game's app ids, renderer options, and known risks live in one readable [JSON file](src/macgamebridge/data/profiles), so a fix for one game cannot break another.
- **Reversible fixes.** `macwin fixes apply` saves a backup before it edits anything, and `macwin fixes undo` restores it.
- **Launch logs.** Every run writes to `~/Library/Logs/MacWin`, and `macwin launch summary` condenses the last one.

## How it works

```mermaid
flowchart LR
    A[macwin CLI] --> B[Sikarugir wrapper<br/>Wine + Rosetta 2]
    B --> C[Windows Steam<br/>your own login]
    C --> D[Your purchased<br/>Windows game]
```

The macOS Steam client will not install Windows-only games. MacWin's path is to run the Windows Steam client inside a dedicated Wine prefix and let Steam handle ownership, downloads, and login exactly as it does on Windows. MacWin finds the wrapper, checks that the game is installed, builds the launch command, and records what happened.

MacWin is an external tool, not a mod and not a port. It prepares the environment the Windows executable needs before it can start.

## Why you can trust it

- **No telemetry and no network calls.** MacWin has no upload command. Its state stays in `~/Library/Application Support/MacWin`.
- **It never sees your Steam password.** You sign in inside the Steam window. MacWin does not ask for, read, or store credentials.
- **Nothing proprietary is bundled.** No game files, Steam files, Wine builds, or Microsoft or Apple DLLs. You install those from their official sources.
- **Zero runtime dependencies.** The CLI is standard-library Python, small enough to read in an afternoon.
- **It leaves macOS security alone.** MacWin does not disable Gatekeeper or strip quarantine attributes.
- **Releases are checked.** Each release ships a `SHA256SUMS` file, and CI runs the test suite and package checks on macOS and Linux for every push.
- **No money involved.** No account, subscription, donations, or paid service.

## FAQ

**Do I need to own the game?**
Yes. MacWin launches games through your own Steam account and does not work with pirated copies.

**Is this an official port?**
No. It runs the unmodified Windows version through a compatibility layer. MacWin is not affiliated with or endorsed by Nicalis, Edmund McMillen, Valve, Apple, or Sikarugir.

**Will it run my other Windows games?**
Maybe, but only the games in the table above have profiles. Adding one is a JSON file plus testing; see the [profile schema](docs/profile-schema.md).

**Why not a Windows VM or a paid compatibility app?**
Those work too. MacWin is for people who want a free setup they can inspect, with each game's quirks written down in a profile instead of spread across forum posts.

**Does it work on Intel Macs?**
Untested. Reports are welcome.

## Help wanted

The fastest way to make MacWin useful is evidence from more Macs.

- **Tried it?** File a [compatibility report](https://github.com/Framor81/MacWin/issues/new?template=compatibility.yml), whether it worked or not.
- **Know Wine graphics?** MECCHA CHAMELEON is the open problem. The [trial log](docs/trial-log.md) lists every renderer tried so far, and ideas are welcome.
- **Want another game supported?** Open an issue with the Steam app id and what happens when you launch it.
- **Want to contribute code?** Read [CONTRIBUTING.md](CONTRIBUTING.md) and the [roadmap](docs/roadmap.md).

If MacWin saved you from setting up a Windows VM, a star helps other Mac players find it.

<details>
<summary><b>Command reference</b></summary>

| Command | What it does |
| --- | --- |
| `macwin list` | List supported game profiles |
| `macwin doctor` (`--json`) | Check macOS, Rosetta, runner, and Steam prerequisites |
| `macwin prefix attach-sikarugir <name> --wrapper <path>` | Register your Sikarugir wrapper |
| `macwin prefix status` | Show the attached prefix and whether Windows Steam is in it |
| `macwin steam apps` | List Steam games installed in the prefix |
| `macwin plan <game>` | Show the launch strategy for a profile |
| `macwin profile <game>` | Print a profile as JSON |
| `macwin launch dry-run <game>` | Print the launch command without running it |
| `macwin launch run <game>` | Launch the game through Windows Steam |
| `macwin launch summary <game>` | Summarize the last launch log |
| `macwin launch stop` | Shut down Wine, Steam, and every game in the prefix |
| `macwin fixes plan <game>` | List available fixes and their backup paths |
| `macwin fixes apply <game> --fix-id <id>` | Apply one fix after saving a backup |
| `macwin fixes undo <game> --fix-id <id>` | Restore the backup |
| `macwin tooling` | Show the free external tooling plan |
| `macwin state` | Show where MacWin keeps its local files |

If Isaac crashes with mods installed, close the game and run `macwin fixes apply repentance --fix-id isaac-disable-mods`. It sets `EnableMods=0` in `options.ini` after saving `options.ini.macwin-mods-backup`.

`launch stop` asks Wine to shut down the prefix, then signals the launchers MacWin started. If macOS still shows stuck processes afterwards, a logout or restart may be needed.

</details>

## Development

```sh
git clone https://github.com/Framor81/MacWin.git
cd MacWin
make test
```

Run the CLI from a checkout with `PYTHONPATH=src python3 -m macgamebridge <command>`. Build and verify release files with `make package`. Set `MACGAMEBRIDGE_PROFILE_DIR` to load profiles from another directory while experimenting.

More detail: [architecture](docs/architecture.md), [profile schema](docs/profile-schema.md), [runnability model](docs/runnability-model.md), [login model](docs/login-model.md), [packaging](docs/packaging.md), [trial log](docs/trial-log.md), and the [v0.1.0a1 release notes](docs/releases/v0.1.0a1.md).

## Sharing and license

Share this repository or a release link. Do not share your configured wrapper, Wine prefix, Steam folder, game files, saves, or logs; each person creates their own wrapper and installs their own games. Review and redact logs before posting them in an issue.

MacWin's code, profiles, and documentation are under the [MIT license](LICENSE). Third-party software and games keep their own terms.
