# MacWin

MacWin is a lightweight, free compatibility launcher for owned Windows Steam games on macOS through Sikarugir and Wine. No Windows VM, MacWin account, subscription, or paid compatibility product is required.

**v0.1.0a1 is a public alpha of MacWin, not an official Isaac port.** MacWin is not affiliated with or endorsed by Nicalis, Edmund McMillen, Valve, Apple, or Sikarugir. It runs the Windows game through a compatibility layer. Users supply their own Steam account and purchased games.

## Install the Alpha

Download `macwin-0.1.0a1-py3-none-any.whl` from [Releases](https://github.com/Framor81/MacWin/releases), then install it with Python 3.10 or later:

```sh
python3 -m venv "$HOME/.local/share/macwin/venv"
source "$HOME/.local/share/macwin/venv/bin/activate"
python -m pip install "$HOME/Downloads/macwin-0.1.0a1-py3-none-any.whl"
macwin --version
macwin doctor
```

Follow the [Isaac setup guide](docs/isaac-setup.md) to create your own Sikarugir wrapper and install Windows Steam. The CLI has no third-party runtime dependencies. It does not bundle a configured wrapper, Wine, Steam, Rosetta, game files, or Microsoft/Apple DLLs.

For an existing wrapper:

```sh
macwin prefix attach-sikarugir steam-main --wrapper "$HOME/Applications/Sikarugir/MacWin.app"
macwin steam apps
macwin launch dry-run repentance
macwin launch run repentance
```

In a new Terminal, activate the same virtual environment before using `macwin`. To restart Windows Steam and Isaac, use `macwin launch stop` followed by `macwin launch run repentance`. Stop closes every game in the selected prefix.

## Compatibility

| Game | Evidence | Status |
| --- | --- | --- |
| The Binding of Isaac: Repentance | Previously opened on one Apple M4 Mac using Sikarugir and Rosetta 2; disabling mods helped after a crash | Alpha workaround, more machines need testing |
| MECCHA CHAMELEON | Direct3D initialization failures; game build rejects Vulkan | Experimental and graphics-blocked |

The last recorded gameplay test is July 22, 2026. A launched process does not prove the game reached its menu. New game updates, Repentance+, online co-op, REPENTOGON, Intel Macs, external Steam libraries, and arbitrary Workshop mods have not been validated for this alpha. Unit tests and CI check the tool, not gameplay. See the [release notes](docs/releases/v0.1.0a1.md).

The project is an external tool, not an in-game mod. A mod can change game content after the game is already running. This project helps prepare the environment needed before the Windows executable can run on macOS.

## Principles

- Free: no payments, donations, subscriptions, or paid service dependencies in MacWin.
- Lightweight: keep the core CLI dependency-free and fast.
- Steam-only: launch through legitimate Steam ownership and runtime flows.
- Per-game profiles: avoid global tweaks that break other games.
- Clear records: every game fix should be captured in a readable profile.
- No redistribution: never ship game files, Steam files, cracked executables, or proprietary DLLs.

## Initial Game Profiles

- MECCHA CHAMELEON
- The Binding of Isaac: Repentance

Each profile records Steam app ids, platform status, graphics translation options, known risks, and launch assumptions.

## Why Windows Steam Matters

The normal macOS Steam client often cannot install Windows-only games. The realistic path is:

```text
macOS
  -> free compatibility runner
    -> Windows Steam in a dedicated prefix
      -> owned Windows Steam game
```

The tool should make that setup understandable and repeatable.

## Compatibility Stack

- Sikarugir's bundled Wine for Windows APIs, with standalone Wine as a fallback
- DXVK or D3DMetal-style translation for DirectX graphics
- Rosetta 2 on Apple Silicon when x86_64 code is involved
- A user-created wrapper; the original trial shared one prefix between both games
- Windows Steam inside the prefix for Steam-only games

## Easy Launch Commands

These source-checkout commands still work. For a fresh source install:

```sh
git clone https://github.com/Framor81/MacWin.git
cd MacWin
git checkout v0.1.0a1
```

Launch The Binding of Isaac: Repentance:

```sh
PYTHONPATH=src python3 -m macgamebridge launch run repentance
```

Launch MECCHA CHAMELEON:

```sh
PYTHONPATH=src python3 -m macgamebridge launch run meccha-chameleon
```

Stop Wine, Windows Steam, or stuck game sessions:

```sh
PYTHONPATH=src python3 -m macgamebridge launch stop
```

Check whether MacWin sees both Steam games:

```sh
PYTHONPATH=src python3 -m macgamebridge steam apps steam-main
```

MECCHA should be launched through MacWin for now, not with Steam's Play button, because MacWin bypasses the top-level Unreal prerequisite bootstrapper that can show the VC++ dialog. On Apple Silicon, the current reproducible MECCHA trial path launches the shipping executable directly with Unreal's `-d3d12` flag through Sikarugir's D3DMetal renderer:

```sh
PYTHONPATH=src python3 -m macgamebridge launch run meccha-chameleon
```

MECCHA is not a working game in this alpha. The command below only reproduces its experimental launch path:

```sh
PYTHONPATH=src python3 -m macgamebridge launch stop
PYTHONPATH=src python3 -m macgamebridge launch run meccha-chameleon
```

Current finding: DXMT and D3DMetal D3D11 attempts still logged Wine's built-in D3D11 feature-level failure on the M4 test machine. Vulkan reached MoltenVK, but MECCHA reported `Unable to launch with RHI 'Vulkan' since the project is not configured to support it.` D3D12 through D3DMetal created a MoltenVK device, then the process exited without a fresh Unreal crash report. Treat MECCHA as graphics-blocked on the current free Sikarugir/Wine stack.

## Quick Start

```sh
PYTHONPATH=src python3 -m macgamebridge list
PYTHONPATH=src python3 -m macgamebridge doctor
PYTHONPATH=src python3 -m macgamebridge doctor --json
PYTHONPATH=src python3 -m macgamebridge steam-paths
PYTHONPATH=src python3 -m macgamebridge steam bootstrap-plan
PYTHONPATH=src python3 -m macgamebridge steam apps steam-main
PYTHONPATH=src python3 -m macgamebridge tooling
PYTHONPATH=src python3 -m macgamebridge checkpoints
PYTHONPATH=src python3 -m macgamebridge plan repentance
PYTHONPATH=src python3 -m macgamebridge profile repentance
PYTHONPATH=src python3 -m macgamebridge launch dry-run repentance
PYTHONPATH=src python3 -m macgamebridge launch run repentance
PYTHONPATH=src python3 -m macgamebridge launch summary repentance
PYTHONPATH=src python3 -m macgamebridge launch stop
```

`launch stop` asks Wine to shut down the active prefix, then signals any parent `wine` launchers started by MacWin. If macOS still reports stuck processes after SIGKILL, they are likely in uninterruptible wait and may require logout or restart.

For Isaac mod troubleshooting, close the game and inspect `macwin fixes plan repentance`, then apply only `macwin fixes apply repentance --fix-id isaac-disable-mods`. This saves `options.ini.macwin-mods-backup` before setting `EnableMods=0`. After closing Isaac, `macwin fixes undo repentance --fix-id isaac-disable-mods` restores that full settings snapshot. The fix discovers Wine usernames and refuses to select between several separate settings files. Historical MECCHA renderer experiments require an explicit `--fix-id`.

## Privacy and Sharing

Share this repository or its release URL. Never upload your configured `MacWin.app`, Wine prefix, Steam folder, game executable, DLLs, saves, logs, or login files. Friends create their own wrapper and install their own games.

MacWin has no telemetry or upload command. Metadata lives in `~/Library/Application Support/MacWin`, and launch logs live in `~/Library/Logs/MacWin`. Review and redact logs before posting an issue. MacWin never asks for Steam credentials; Steam manages its own login state inside your private wrapper.

Only MacWin's code, profiles, and documentation are covered by the [MIT license](LICENSE). Third-party software and games have their own terms.

## Development

```sh
PYTHONPATH=src python3 -m unittest discover
python3 -m pip install build
python3 -m build
python3 scripts/check-release.py dist
```

Convenience commands:

```sh
make test
make doctor
make setup-guide
make checkpoints
make state
```

## Current Shape

This repo currently provides:

- A lightweight CLI
- Profile validation
- System diagnostics
- Free runner discovery
- Steam path discovery
- Launch-plan rendering
- Focused unit tests
- Architecture and profile documentation
- Free tooling and login model documentation
- Engineering checkpoints

The working engineering roadmap lives at [docs/WORKING_ROADMAP.md](docs/WORKING_ROADMAP.md).

## Next Step Note

Add Gatekeeper-aware runner diagnostics. MacWin should detect when Wine Stable is installed but blocked by macOS Gatekeeper and show clear approval steps instead of letting users hit the confusing "Apple could not verify Wine Stable is free of malware" dialog.

## Current Trial Result

The Binding of Isaac base app `250900` is installed in the Sikarugir `MacWin.app` wrapper, and the first manual run opened successfully on 2026-07-22. After a later `isaac-ng.exe` page fault, the OpenAL experiment was undone because it prevented launch. The active Isaac checkpoint is now the reversible `isaac-disable-mods` fix, which sets `EnableMods=0` in `options.ini` after saving a backup.

MECCHA CHAMELEON app `4704690` is installed. The VC++ 2015-2022 x64 redistributable is present in the prefix, and MacWin now has reversible `meccha-app-local-vcrun2022-x64` and `meccha-app-local-dxmt-renderer` fixes. Because the top-level Unreal bootstrapper still shows the VC++ prerequisite dialog, the MECCHA profile launches `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe` directly with `SteamAppId=4704690`. The current profile uses `-d3d12` with D3DMetal as the best reproducible free trial, but MECCHA is currently marked graphics-blocked on this M4 setup.

The alpha adds portable profile packaging and targeted fix selection. The next milestone is clean-machine Isaac validation and renderer/Gatekeeper diagnostics. Profiles live in `src/macgamebridge/data/profiles`; `MACGAMEBRIDGE_PROFILE_DIR` overrides the directory for experiments.
