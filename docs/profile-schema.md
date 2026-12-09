# Profile Schema

Every field a game profile can use. **Most people never need this:** MacWin's **Game Settings** writes a valid profile for you; see [Add a game](add-a-game.md). This page is for fixes and for writing a profile by hand.

Built-in profiles live in [`profiles/`](../profiles) and ship inside the app. Your own go in `~/Library/Application Support/MacWin/profiles` (**Help → Open My Profiles Folder**); MacWin loads them within seconds, and one with the same `id` as a built-in profile replaces it. Check a file with `macwin profile check my-game.json`.

Full example: [meccha-chameleon.json](../profiles/meccha-chameleon.json).

## Writing a profile by hand

The easy way is to save a game in **Game Settings** and then open its file from **Help → Open My Profiles Folder**. To start from nothing, use a plain-text editor (in TextEdit: **Format → Make Plain Text**, and turn off **Edit → Substitutions → Smart Quotes**) and save the file as `<id>.json`:

```json
{
  "id": "lethal-company",
  "name": "Lethal Company",
  "steam_app_ids": { "game": 1966720 },
  "platform_status": { "native_macos": false, "listed_windows_requirement": "Windows 10 64-bit" },
  "compatibility": { "preferred_backend": "sikarugir", "graphics": ["d3dmetal"] },
  "status": { "rating": "experimental", "tested_on": "2026-12-03", "hardware": "Apple M4" },
  "risk_notes": [],
  "launch": {
    "steam_required": true,
    "default_executable": "Lethal Company.exe",
    "arguments": ["-force-d3d11"],
    "renderer": "d3dmetal"
  }
}
```

- `id`: lowercase letters, numbers and hyphens, and the same as the file name.
- The app ID is the number in the game's Steam store link, written without quotes.
- `default_executable` is the program's path inside the game folder, exactly, `.exe` included. Leave it out to start the game through Steam.
- Use straight quotes, and a comma after every item except the last in each `{ }` or `[ ]`.

If something is wrong, MacWin shows "Couldn't load …" at the top of the Library, with the line and the fix.

## Required

```json
{
  "id": "my-game",
  "name": "My Game",
  "steam_app_ids": { "game": 123456 },
  "platform_status": { "native_macos": false, "listed_windows_requirement": "Windows 10" },
  "compatibility": { "preferred_backend": "sikarugir", "graphics": ["d3dmetal"] }
}
```

- `id`: lowercase letters, numbers and hyphens, matching the file name (`my-game.json`). This is what Terminal users type: `macwin launch run my-game`.
- `steam_app_ids`: use `game` (or `base_game` plus DLC ids). The first of `base_game` or `game` is the one launched.

## `status`

```json
"status": { "rating": "tweaks-required", "tested_on": "2026-12-03", "hardware": "Apple M4" }
```

Ratings: `works`, `tweaks-required`, `experimental`, `broken`, in lowercase. `tested_on` is year-month-day. Only rate what you actually played.

## `risk_notes`

```json
"risk_notes": ["Play in fullscreen: in a window, the camera can spin."]
```

A list of short notes players need, shown alongside the game. Detailed test notes (what you tried, logs) go in [docs/trial-log.md](trial-log.md).

## `launch`

| Field | Meaning |
| --- | --- |
| `steam_required` | Default `true`. When the game is started from its own executable, MacWin first makes sure Windows Steam is running and signed in. |
| `default_executable` | Path inside the game's install folder. When set, MacWin starts this file directly instead of using Steam's `-applaunch`. Useful when a launcher or prerequisite dialog fails under Wine. |
| `arguments` | Arguments for the executable, such as `["-d3d12"]`. |
| `renderer` | Sikarugir renderer to load: `d3dmetal`, `dxmt` or `dxvk` (lowercase). Check it with `macwin diagnose <id>`. |
| `env` | Extra environment variables, such as `{"WINEDLLOVERRIDES": "xinput1_3=n,b"}`. Applied last. |
| `retina` | `true` draws at the screen's full Retina resolution (Wine's RetinaMode, set right before the game starts). Sharper, slower. Game Settings → Retina resolution. |

Game Settings → Show frame rate adds `"MTL_HUD_ENABLED": "1"` to `env`, which turns on Metal's performance overlay. **Top left** also adds `"MTL_HUD_ALIGNMENT": "topleft"`; without it the overlay sits top right.

## `fixes`

Changes MacWin can make to a game's files, and undo. Each fix has `id`, `title`, `description`, `type`, and optionally `"experimental": true`. Experimental fixes only apply when named with `--fix-id`. A fix found to do harm gets `"retired": true`: it is never applied again, the app only offers Undo, and MacWin undoes it before Play and in Repair.

### `ini-set`

Sets `key=value` in a settings file after saving a backup next to it.

```json
{
  "id": "isaac-disable-mods",
  "title": "Disable Isaac mods for a clean launch test",
  "description": "Sets EnableMods=0 after saving a backup.",
  "type": "ini-set",
  "file": "{documents}/My Games/Binding of Isaac Repentance/options.ini",
  "key": "EnableMods",
  "value": "0",
  "backup_suffix": ".macwin-mods-backup"
}
```

`backup_suffix` is optional (default `.macwin-backup`). MacWin refuses to apply if a backup already exists or the key isn't in the file.

### `copy-files`

Copies named files into a folder and writes a manifest, so undo removes only the files MacWin copied.

```json
{
  "id": "my-game-vcrun",
  "title": "Copy the VC++ runtime next to the game",
  "description": "Some games look for runtime DLLs in their own folder.",
  "type": "copy-files",
  "from": "{prefix}/drive_c/windows/system32",
  "to": "{game}",
  "files": ["msvcp140.dll", "vcruntime140.dll"],
  "manifest": ".macwin-my-game-vcrun.json"
}
```

`manifest` is optional (default `.macwin-<id>.json`). Files already in the destination are left alone and never removed.

### Placeholders

| Placeholder | Resolves to |
| --- | --- |
| `{game}` | The game's install folder, from its Steam manifest |
| `{prefix}` | The Wine prefix (the folder that contains `drive_c`) |
| `{wrapper}` | The Sikarugir `.app` attached to the prefix |
| `{documents}` | The Wine user's Documents folder. Must start the path. If several Wine users have the file, MacWin refuses to guess. |

Unknown keys, fix types and placeholders are rejected when profiles load, with a message saying what to fix.

## Rules

- Never include account data, install-specific paths from your own Mac, or copied proprietary files.
- If a game needs something these two fix types can't express, open an issue rather than adding game-specific code.
