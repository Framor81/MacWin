# Trial Log

Raw notes from the maintainer's test machine (Apple M4, Sikarugir wrapper, Rosetta 2). These are observations, not compatibility guarantees. The user-facing summary lives in the [README](../README.md).

## The Binding of Isaac: Repentance

Base app `250900` is installed in the Sikarugir `MacWin.app` wrapper, and the first manual run opened successfully on 2026-07-22. After a later `isaac-ng.exe` page fault, an OpenAL experiment was undone because it prevented launch. The active Isaac checkpoint is the reversible `isaac-disable-mods` fix, which sets `EnableMods=0` in `options.ini` after saving a backup.

## MECCHA CHAMELEON

**Status (2026-12-03): graphics now load; gameplay untested.**

App `4704690` is installed with the VC++ 2015-2022 x64 runtime. The profile launches `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe` directly with `-d3d12`, because the top-level Unreal bootstrapper shows a VC++ prerequisite dialog. The game then starts the Windows Steam client itself, which may ask you to sign in.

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

### Still unknown

- Whether the game reaches its menu and is playable (needs a Steam sign-in and a person watching).
- Whether the DXMT and DXVK renderers load correctly the same way. Only D3DMetal was verified.
- The Vulkan path stays rejected by the game itself: `Unable to launch with RHI 'Vulkan' since the project is not configured to support it.`

## Next

- Clean-machine Isaac validation on other Macs.
- Gatekeeper-aware runner diagnostics: detect when Wine Stable is installed but blocked by Gatekeeper and show approval steps instead of the "Apple could not verify" dialog.
- Renderer diagnostics.
- Play-test MECCHA past its menu now that D3DMetal loads.

The working engineering roadmap lives at [WORKING_ROADMAP.md](WORKING_ROADMAP.md).
