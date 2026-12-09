# Runnability Model

> Historical design note from before MacWin became a Mac app (0.2.0). The current design is in [architecture.md](../architecture.md).

The project makes Windows-only Steam games runnable on macOS by coordinating a compatibility environment. It does not convert the game into a native Mac build.

## Runtime Path

```text
macOS
  -> Wine or Sikarugir wrapper
    -> dedicated Windows Steam prefix
      -> Windows Steam
        -> owned Steam game
```

## What The Tool Can Automate

- Check whether free dependencies are present.
- Create a per-game prefix directory.
- Open the correct runner.
- Launch Windows Steam inside that prefix.
- Record game-specific graphics preferences.
- Build a dry-run launch command.
- Collect logs.
- Show known compatibility risks.

## What The Tool Cannot Guarantee

- Every game will launch.
- Anti-cheat games will work.
- Multiplayer services will work.
- Steam will expose every depot in every environment.
- DirectX 12 games will perform well.
- Games with custom launchers will behave correctly without tweaks.

## Game Ratings

Each profile should eventually include a runnability rating:

- `unknown`: not tested.
- `boots`: reaches a window or main process.
- `menu`: reaches the main menu.
- `playable`: runs a normal gameplay session.
- `tweaks-required`: works only with documented settings.
- `blocked`: known blocker such as anti-cheat, DRM, missing media stack, or graphics failure.

## Current Observations

### The Binding of Isaac: Repentance

- Status: `tweaks-required`
- Date: 2026-07-22
- Runner: Sikarugir
- Wrapper: `MacWin.app`
- Evidence: Steam app manifest `250900` is installed, and the user reported the game opened and appeared to run well.
- Launch command: `macwin launch run repentance` starts app id `250900` and writes local logs.
- Reverted fix: `isaac-disable-bundled-openal` was tried after a crash, but it prevented launch and was undone.
- Active test fix: `isaac-disable-mods` sets `EnableMods=0` with an `options.ini` backup. The latest Isaac log showed Stats+ Lua errors and missing entity config warnings before the minidump.
- Note: Repentance DLC may not appear as a separate app manifest even when present in-game.

### MECCHA CHAMELEON

- Status: `tweaks-required` (runs through D3DMetal with Windows Steam open)
- Date: 2026-12-03
- Runner: Sikarugir
- Wrapper: `MacWin.app`
- Evidence: Steam app manifest `4704690` is installed.
- Runtime: Microsoft Visual C++ 2015-2022 Redistributable x64 registry key is present with `Installed=1`.
- Active fix: `meccha-app-local-vcrun2022-x64` copies the x64 runtime DLLs next to `PenguinHotel.exe` and writes an undo manifest.
- Launch path: MacWin bypasses the top-level Unreal bootstrapper and launches `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe` directly with `SteamAppId=4704690`.
- Renderer history: DXMT and D3DMetal D3D11 attempts still logged Wine's built-in D3D11 feature-level failure on Apple M4.
- Vulkan result: the game reached MoltenVK, then reported `Unable to launch with RHI 'Vulkan' since the project is not configured to support it.`
- Current renderer trial: `-d3d12` through D3DMetal created a MoltenVK device, then the process exited without a fresh Unreal crash report. Keep this as the reproducible trial path, but do not mark MECCHA runnable yet.
- Historical renderer fix: `meccha-app-local-dxmt-renderer` copies DXMT's `d3d10core.dll`, `d3d11.dll`, `dxgi.dll`, `nvapi64.dll`, `nvngx.dll`, and `winemetal.dll` next to the shipping executable because Wine ignored the env-only renderer route. It is not the active MECCHA path.
