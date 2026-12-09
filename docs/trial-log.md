# Trial Log

Raw notes from the maintainer's test machine (Apple M4, Sikarugir wrapper, Rosetta 2). These are observations, not compatibility guarantees. The user-facing summary lives in the [README](../README.md).

**0.2.0 (Swift, 2026-12-03):** the Swift `macwin` matched the Python CLI's output on 21 read-only commands. MECCHA's `diagnose` showed D3DMetal loaded and rendering, and Isaac played from both the Swift CLI and the app's Play button, including signing in to Steam from the app.

One finding: Steam allows one signed-in client per account. Signing in to a second wrapper's Steam logs the first one out, and MacWin's sidebar then shows **Not signed in** for it.

## Phasmophobia

**Status (2026-12-03): plays on the M4 test Mac**, with ghost voice recognition working.

Launched through Steam (`-applaunch`), it failed with "Failed to initialize graphics": Steam's environment has no D3DMetal, and Wine's own Direct3D 11 could not create a device. The profile starts `Phasmophobia.exe` with D3DMetal instead, and Unity then reports `Direct3D 11.0`, `AMD Compatibility Mode`.

Voice recognition no longer depends on Windows' speech service. The game ships its own offline recognizer, `libRecognissimo.dll` with Vosk models in `StreamingAssets/LanguageModels`, so it runs under Wine like any other DLL. Set **Options → Other → Voice Recognition** to **Vosk**, not Windows. It needs only microphone access, which MacWin.app requests.

## PEAK and Raft

**Status (2026-12-03): both play well on the M4 test Mac**, voice chat included. A little occasional stutter, not bad; frame rate not measured.

Both are Unity games that MacWin starts from their own executable (`PEAK.exe`, `Raft.exe`) with D3DMetal, while Windows Steam stays signed in. Starting them through Steam's `-applaunch` would give them Steam's environment, without MacWin's renderer settings. Unity's `Player.log` reports the graphics device as `Direct3D 11.0`, renderer `AMD Compatibility Mode`, which is how D3DMetal presents itself. PEAK reached its lobby with Steam and Epic Online Services signed in; Raft loaded and saved a game. Raft logged an unreadable old settings file (probably synced from a Windows PC through Steam Cloud) and fell back to default settings.

Raft in a window makes the camera spin endlessly with a trackpad; in fullscreen it plays normally. Wine only reliably locks the cursor to a fullscreen window on macOS.

Voice chat needs microphone permission: MacWin.app declares it, so macOS asks the first time a game started from MacWin uses the microphone.

## The Binding of Isaac: Repentance

**Status (2026-12-03): plays on the M4 test Mac** with `macwin launch run repentance`, Workshop mods enabled (External Item Descriptions, Stats+, True Co-op and others). No fixes were needed for this run.

Base app `250900` is installed in the Sikarugir `MacWin.app` wrapper, and the first manual run opened successfully on 2026-07-22. After a later `isaac-ng.exe` page fault, an OpenAL experiment was undone because it prevented launch. The active Isaac checkpoint is the reversible `isaac-disable-mods` fix, which sets `EnableMods=0` in `options.ini` after saving a backup.

## MECCHA CHAMELEON

**Status (2026-12-03): runs on the M4 test Mac** with `macwin launch run meccha-chameleon`.

App `4704690` is installed with the VC++ 2015-2022 x64 runtime. The profile launches `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe` directly with `-d3d12`, because the top-level Unreal bootstrapper shows a VC++ prerequisite dialog. Because the game is started directly rather than through Steam, it needs Windows Steam running and signed in. `launch run` starts Steam if needed and waits until Steam's connection log reports `Logged On` before starting the game. Sign in yourself the first time; Steam remembers it.

### What was actually wrong

The July runs (DXMT D3D11, D3DMetal D3D11 and D3D12) all logged `wined3d_adapter_create`, meaning **Wine's built-in graphics were used and the intended layer never loaded.** MacWin passed the renderer folder through `WINEDLLPATH` with `n,b` overrides. Wine searches `WINEDLLPATH` after its own built-in DLLs, so its own `d3d11`/`d3d12`/`dxgi` won.

Sikarugir's launcher sets these instead, and MacWin now does too:

- `WINEDLLPATH_PREPEND` → `renderer/<name>/wine` (searched before Wine's built-ins)
- for D3DMetal: `CX_D3DMETALPATH` → `renderer/d3dmetal/external`, `CX_APPLEGPTK_LIBD3DSHARED_PATH` → `external/libd3dshared.dylib`, and `ROSETTA_ADVERTISE_AVX=1`

With that, a 45-second run shows D3DMetal translating D3D12 command lists and compiling shaders, controller input initializing, and no wined3d fallback. Check it yourself with:

```sh
macwin diagnose meccha-chameleon
```

Earlier hand-copied D3DMetal DLLs in the game folder were moved to `Chameleon/Binaries/Win64/.macwin-stray-d3dmetal-backup/`; the result above does not depend on them.

### Second problem: sync settings

With Steam open, the first launches still died instantly with an empty log. The wrapper's `Info.plist` turns on `WINEESYNC` and `WINEMSYNC`, and Sikarugir's launcher starts every process with them. MacWin did not, and Wine will not share one prefix between processes with mismatched msync. MacWin now copies both settings from the wrapper, and the game runs.

### Still unknown

- Longer play sessions, online play, and other Macs.
- Whether the DXMT and DXVK renderers load correctly the same way. Only D3DMetal was verified.
- The Vulkan path stays rejected by the game itself: `Unable to launch with RHI 'Vulkan' since the project is not configured to support it.`

## Next

- Clean-machine Isaac validation on other Macs.
- Gatekeeper-aware runner diagnostics: detect when Wine Stable is installed but blocked by Gatekeeper and show approval steps instead of the "Apple could not verify" dialog.
- Renderer diagnostics.

The working engineering roadmap lives at [WORKING_ROADMAP.md](history/WORKING_ROADMAP.md).
