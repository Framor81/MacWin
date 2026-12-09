# MacWin Working Roadmap

> Historical engineering notes. Some commands here (`state`, `tooling`, `checkpoints`, `steam bootstrap-plan`) were removed after 0.1.0a2; run `macwin --help` for the current ones.

This is the engineering source of truth for building MacWin from scaffold to friend-testable trial app.

## Product Rules

1. Free only.
2. No Windows VM.
3. Steam games only.
4. No paid compatibility tools.
5. No Steam credential handling.
6. No game file redistribution.
7. No DRM bypass.
8. No silent system installs.

## Current Architecture

```text
MacWin CLI
  -> profiles
  -> diagnostics
  -> free tooling checks
  -> local app state
  -> prefix management
  -> Steam manifest parsing
  -> dry-run launch planning
  -> future launch execution
```

The CLI remains the stable core. A future app UI should call CLI commands or import the same core modules.

## Runner Policy

MacWin ranks free runners in this order:

1. Sikarugir, preferred when available for friends and app-like usage.
2. Wine, supported as the direct CLI fallback.

Wine Stable can trigger macOS Gatekeeper warnings. MacWin should report that clearly and avoid treating a manual security approval as a normal background step.

## Local State

MacWin stores non-secret local data under:

```text
~/Library/Application Support/MacWin
~/Library/Logs/MacWin
~/Library/Caches/MacWin
```

Allowed local data:

1. selected runner id
2. prefix id
3. profile id
4. launch summaries
5. log paths
6. non-secret compatibility settings

Never store:

1. Steam usernames
2. Steam passwords
3. Steam Guard codes
4. session tokens
5. cookies
6. payment data
7. game binaries

## Completed Checkpoints

Current local status as of 2026-07-22:

1. Test suite passes.
2. Rosetta is installed.
3. Steam is detected.
4. `steam-main` prefix metadata exists under MacWin app state.
5. Wine is installed and detected.
6. Sikarugir is installed and preferred.
7. `steam-main` is linked to `~/Applications/Sikarugir/MacWin.app` on the original test machine.
8. Prefix listing is implemented.
9. Steam bootstrap planning is implemented.
10. Windows Steam is installed inside the Sikarugir wrapper prefix.
11. The Binding of Isaac base app `250900` is installed.
12. The user reported Isaac opened and appeared to run well.
13. MECCHA CHAMELEON app `4704690` is installed.
14. MacWin can apply `meccha-app-local-vcrun2022-x64` after VC++ redistributable detection fails inside the game.
15. MacWin can apply `isaac-disable-mods` after Isaac logs point to mod loading and Lua errors before a crash.
16. MacWin can bypass MECCHA's top-level Unreal prerequisite bootstrapper by launching `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe` directly.
17. MacWin has `launch stop` to shut down Wine/Steam processes for the active prefix and report stuck parent processes.
18. MacWin tried DXMT and D3DMetal D3D11 paths after the Apple M4 D3D11 feature-level error; both still logged Wine's built-in D3D11 feature-level failure.
19. MacWin can apply `meccha-app-local-dxmt-renderer`, but this is now a historical experiment rather than the active MECCHA path.
20. MECCHA's Vulkan path was tested and rejected by the game with `Unable to launch with RHI 'Vulkan' since the project is not configured to support it.`
21. MECCHA's current reproducible free trial is `-d3d12` through D3DMetal, but it was marked graphics-blocked after the process exited without a fresh Unreal crash report.
22. 2026-12-03: those runs never used D3DMetal. MacWin now sets `WINEDLLPATH_PREPEND` and the `CX_D3DMETALPATH` variables like Sikarugir's launcher, and `macwin diagnose` confirms D3DMetal renders. With the wrapper's esync/msync settings passed through, MECCHA runs on the M4 test Mac.

### CP01: Scaffold Health

Command:

```sh
make test
```

Acceptance: all tests pass.

### CP02: Machine Readiness

Command:

```sh
make doctor
```

Acceptance: macOS, CPU, Rosetta, Steam, and runner status are reported.

### CP03: Free Setup Guide

Command:

```sh
make setup-guide
```

Acceptance: only free tooling is listed.

### CP04: Local State

Command:

```sh
make state
```

Acceptance: app support, config, prefix, log, and cache paths are shown.

### CP05: Prefix Status

Command:

```sh
PYTHONPATH=src python3 -m macwin prefix status steam-main
```

Acceptance: missing or ready prefix is reported without crashing.

### CP06: Dry-Run Launch

Command:

```sh
PYTHONPATH=src python3 -m macwin launch dry-run repentance
```

Acceptance: a launch command or precise blockers are shown.

## Next Checkpoints

### CP07: Prefix Create

Command:

```sh
PYTHONPATH=src python3 -m macwin prefix create steam-main
```

Acceptance:

1. Creates the prefix directory.
2. Creates local non-secret metadata.
3. Does not install Steam.
4. Does not launch Wine.
5. Does not write outside MacWin app-state paths.

Current status: complete locally for `steam-main`.

### CP08: Prefix Metadata

Command:

```sh
PYTHONPATH=src python3 -m macwin prefix list
```

Acceptance:

1. Lists known prefixes.
2. Shows created date.
3. Shows selected runner if configured.
4. Shows whether Windows Steam is detected.

Current status: complete locally for `steam-main`.

### CP09: MECCHA VC++ Fix

Command:

```sh
PYTHONPATH=src python3 -m macwin fixes plan meccha-chameleon
PYTHONPATH=src python3 -m macwin fixes apply meccha-chameleon
PYTHONPATH=src python3 -m macwin launch run meccha-chameleon
```

Acceptance:

1. Shows `meccha-app-local-vcrun2022-x64`.
2. Copies VC++ runtime DLLs next to `PenguinHotel.exe`.
3. Writes `.macwin-vcrun2022-x64.json` for safe undo.
4. Dry-run command targets `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe`.
5. Dry-run command includes `WINEDLLPATH`, `WINEDLLOVERRIDES`, and `-d3d11`.
6. Applies `meccha-app-local-dxmt-renderer` and writes `.macwin-dxmt-renderer.json`.
7. Launch no longer shows the VC++ redistributable dialog from the top-level Unreal bootstrapper or the Wine built-in D3D11 feature-level error.

Current status: VC++ and app-local DXMT fixes are applied locally, the profile bypasses the bootstrapper, and the profile uses DXMT. User visual confirmation is the remaining checkpoint.

### CP10: Isaac Clean Mods Test

Command:

```sh
PYTHONPATH=src python3 -m macwin fixes plan repentance
PYTHONPATH=src python3 -m macwin fixes apply repentance
PYTHONPATH=src python3 -m macwin launch run repentance
```

Acceptance:

1. Shows `isaac-disable-mods`.
2. Saves `options.ini.macwin-mods-backup`.
3. Sets `EnableMods=0`.
4. Isaac starts without the previous Stats+ Lua error path.

Current status: fix applied locally. Steam did not produce a new Isaac crash report after the change, so user visual confirmation is the remaining checkpoint.

### CP11: Prefix Stop

Command:

```sh
PYTHONPATH=src python3 -m macwin launch stop
```

Acceptance:

1. Runs Sikarugir's bundled `wineserver -k` for `steam-main`.
2. Signals parent `wine` processes launched by MacWin.
3. Reports any processes that remain stuck after SIGKILL.

Current status: implemented. On 2026-07-22, four stale Wine parent processes stayed in uninterruptible macOS wait after SIGKILL, so logout or restart may be required to clear those entries.

Current status: implemented.

### CP09: Steam Bootstrap Plan

Command:

```sh
PYTHONPATH=src python3 -m macwin steam bootstrap-plan
```

Acceptance:

1. Explains how Windows Steam will be installed.
2. Shows blocker status.
3. Requires explicit user action for any installer launch.
4. Does not download or install by default.

Current status: implemented. On this Mac, the current blocker is the missing free runner.

### CP10: Steam App Detection

Command:

```sh
PYTHONPATH=src python3 -m macwin steam apps steam-main
```

Acceptance:

1. Scans prefix `steamapps` directories.
2. Parses `appmanifest_*.acf`.
3. Maps app ids back to profiles.
4. Reports base game and DLC ids separately.

Current status: implemented.

### CP11: JSON Output

Command:

```sh
PYTHONPATH=src python3 -m macwin doctor --json
```

Acceptance:

1. UI-facing commands can return stable JSON.
2. Text output remains available for humans.
3. Tests cover the JSON contracts.

Current status: started with `doctor --json`.

### CP12: Real Launch

Command:

```sh
PYTHONPATH=src python3 -m macwin launch run repentance
```

Acceptance:

1. Validates blockers first.
2. Runs only when a dry-run is ready.
3. Writes logs locally.
4. Writes launch summary JSON.
5. Does not upload logs.

Current status: complete. `launch run repentance` starts app id `250900` through the Sikarugir wrapper and writes `latest.log` plus `latest.json`.

## Phase Plan

### Phase 1: Foundation

Status: mostly complete.

1. Dependency-free Python CLI.
2. JSON game profile registry.
3. Free tooling checks.
4. System diagnostics.
5. Local app-state path model.
6. Prefix readiness status.
7. Steam ACF parser.
8. Dry-run launch blocker reporting.

### Phase 2: Prefix Bootstrap

Status: active.

1. Create prefixes.
2. Write prefix metadata.
3. List prefixes.
4. Select runner per prefix.
5. Keep all prefix writes under MacWin app state.

### Phase 3: Windows Steam Flow

Status: planned.

1. Detect Windows Steam executable inside prefix.
2. Plan Windows Steam install.
3. Launch installer only after explicit confirmation.
4. Keep Steam login inside Steam.
5. Never store Steam credentials.

### Phase 4: Game Detection

Status: planned.

1. Parse installed Steam app manifests.
2. Map app ids to MacWin profiles.
3. Report base game and DLC status.
4. Identify missing install steps.

### Phase 5: Launch And Logs

Status: planned.

1. Convert dry-run into real launch.
2. Stream Wine output to local logs.
3. Write launch summary JSON.
4. Classify launch result.

### Phase 6: Compatibility Fixes

Status: planned.

1. Add profile fix declarations.
2. Plan fixes without applying them.
3. Apply fixes explicitly.
4. Back up touched local config files.
5. Never modify game binaries.

### Phase 7: Trial App

Status: planned.

1. Add stable JSON for UI-facing commands.
2. Build a lightweight UI over the CLI.
3. Keep CLI usable without UI.
4. Package source zip first.
5. Package unsigned app for friend testing later.
