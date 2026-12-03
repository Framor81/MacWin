# Trial Log

Raw notes from the maintainer's test machine (Apple M4, Sikarugir wrapper, Rosetta 2). These are observations, not compatibility guarantees. The user-facing summary lives in the [README](../README.md).

## The Binding of Isaac: Repentance

Base app `250900` is installed in the Sikarugir `MacWin.app` wrapper, and the first manual run opened successfully on 2026-07-22. After a later `isaac-ng.exe` page fault, an OpenAL experiment was undone because it prevented launch. The active Isaac checkpoint is the reversible `isaac-disable-mods` fix, which sets `EnableMods=0` in `options.ini` after saving a backup.

## MECCHA CHAMELEON

MECCHA is not a working game in this alpha. App `4704690` is installed and the VC++ 2015-2022 x64 redistributable is present in the prefix. MacWin has reversible `meccha-app-local-vcrun2022-x64` and `meccha-app-local-dxmt-renderer` fixes; both require an explicit `--fix-id`.

Launch MECCHA through MacWin, not Steam's Play button. The top-level Unreal bootstrapper shows a VC++ prerequisite dialog, so the profile launches `Chameleon/Binaries/Win64/PenguinHotel-Win64-Shipping.exe` directly with `SteamAppId=4704690` and Unreal's `-d3d12` flag through Sikarugir's D3DMetal renderer:

```sh
macwin launch stop
macwin launch run meccha-chameleon
```

Findings so far:

- DXMT and D3DMetal D3D11 attempts logged Wine's built-in D3D11 feature-level failure.
- Vulkan reached MoltenVK, but the game reported `Unable to launch with RHI 'Vulkan' since the project is not configured to support it.`
- D3D12 through D3DMetal created a MoltenVK device, then the process exited without a fresh Unreal crash report.

In short, the game expects a Windows graphics card with Direct3D support, and no free translation layer tried so far gives it one it accepts on Apple Silicon. Treat MECCHA as graphics-blocked on the current free Sikarugir/Wine stack. The search for a workaround is ongoing.

## Next

- Clean-machine Isaac validation on other Macs.
- Gatekeeper-aware runner diagnostics: detect when Wine Stable is installed but blocked by Gatekeeper and show approval steps instead of the "Apple could not verify" dialog.
- Renderer diagnostics.
- Keep looking for a MECCHA graphics workaround: other D3DMetal and DXMT versions, newer Wine engines, and other Unreal renderer flags.

The working engineering roadmap lives at [WORKING_ROADMAP.md](WORKING_ROADMAP.md).
