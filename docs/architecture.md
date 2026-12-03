# Architecture

## Goal

Build a macOS external tool that makes Windows-only Steam games easier to run by managing compatibility configuration per game.

The tool should be a launcher and profile manager. It should not patch commercial game binaries, redistribute files, or bypass Steam ownership checks.

## Why External Tool Instead Of Mod

Game mods usually live inside the game's supported modding surface: Lua scripts, Workshop content, config files, assets, or plugin DLLs loaded by the game. They are useful after the executable runs.

macOS compatibility needs to happen before that point. The tool has to prepare a Windows-like environment, route graphics calls, expose expected filesystem paths, and launch the game process. That makes it an external compatibility wrapper.

## Components

MacWin is one Swift package. The app and the `macwin` CLI share `MacWinKit`, so they behave the same.

| Piece | File | Job |
| --- | --- | --- |
| Profiles | `Profiles.swift` | Load and validate the JSON profiles in `profiles/` |
| Steam library | `SteamLibrary.swift` | Read Windows Steam's app manifests and cached artwork |
| Prefixes | `Prefixes.swift` | Record which Sikarugir wrapper backs each prefix |
| Setup | `Setup.swift` | Clone the template, unpack the engine, build the prefix, install Steam |
| Sign-in | `SteamSession.swift` | Tell whether this wrapper's Steam is running and signed in |
| Launch | `Launch.swift` | Build the Wine environment and command for a game; start and stop it |
| Fixes | `Fixes.swift` | Apply and undo a profile's `ini-set` and `copy-files` fixes |
| Diagnostics | `Diagnostics.swift` | `doctor`, and which graphics layer a game loaded |
| App | `Sources/MacWinApp` | Library, Setup and About windows |

## Free-First Backend Policy

The project should be useful without paid software. Paid runners can be documented later as optional alternatives, but the default design should not depend on them.

Supported free-first targets:

- Sikarugir wrapper apps where available.
- Wine command line backends available on PATH.
- Future custom Wine builds, if they can be installed and used legally.

Runner preference:

1. Sikarugir for friend-facing wrapper workflows.
2. Wine for direct CLI fallback.

Out of scope for the core path:

- Paid-only compatibility products as a requirement.
- Bundled proprietary Apple or Microsoft components.
- Downloading Steam game depots outside a user's legitimate account flow.


## CLI Boundaries

The CLI should answer four questions before it launches anything:

- Which game profile is being used?
- Which runner is available?
- Which Steam environment will own the install?
- Which prefix will isolate the game?

When those answers are missing, the tool should explain what is missing instead of guessing.

## Login Boundary

Users log in directly through Windows Steam inside the compatibility prefix. The tool must never collect, store, or proxy Steam credentials.

The launcher may remember that a prefix exists, but Steam owns all account state.

## Hard Problems

- Steam DRM and Steamworks initialization must remain legitimate and user-owned.
- Multiplayer games may rely on anti-cheat, networking middleware, or platform APIs that behave poorly under compatibility layers.
- DirectX 11 and DirectX 12 paths may need different translation backends.
- Apple Silicon adds x86_64 translation concerns through Rosetta 2.
- Some games embed launchers or native plugins that require game-specific tweaks.
