# Profile Schema

Profiles live in `src/macgamebridge/data/profiles/*.json` and ship inside the Python package. Set `MACGAMEBRIDGE_PROFILE_DIR` to use a local profile directory instead.

## Required Fields

```json
{
  "id": "repentance",
  "name": "The Binding of Isaac: Repentance",
  "steam_app_ids": {
    "base_game": 250900,
    "dlc": 1426300
  },
  "platform_status": {
    "native_macos": false,
    "listed_windows_requirement": "Windows 10"
  },
  "compatibility": {
    "preferred_backend": "wine",
    "graphics": ["dxvk", "d3dmetal"]
  }
}
```

## Optional Fields

- `risk_notes`: user-facing warnings about Steam, anti-cheat, DLC, multiplayer, launchers, or known runtime issues.
- `launch.steam_required`: whether the game should launch through Steam.
- `launch.default_executable`: known executable path relative to the Steam install, if discovered. MacWin launches this directly and sets the Steam app id environment, which can bypass prerequisite bootstrappers that block under Wine.
- `launch.renderer`: Sikarugir renderer to expose for this launch, such as `dxmt`, `dxvk`, or `d3dmetal`.
- `launch.arguments`: executable arguments, such as `["-d3d11"]` for Unreal games that need a specific Direct3D path.

## Naming Rules

- `id` should be lowercase ASCII with hyphens.
- Steam app ids should remain numeric.
- Risk notes should be short and factual.
- Do not include secrets, account data, install-specific paths, or copied proprietary configuration.
