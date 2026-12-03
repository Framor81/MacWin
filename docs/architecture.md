# Architecture

## Goal

Build a macOS external tool that makes Windows-only Steam games easier to run by managing compatibility configuration per game.

The tool should be a launcher and profile manager. It should not patch commercial game binaries, redistribute files, or bypass Steam ownership checks.

## Why External Tool Instead Of Mod

Game mods usually live inside the game's supported modding surface: Lua scripts, Workshop content, config files, assets, or plugin DLLs loaded by the game. They are useful after the executable runs.

macOS compatibility needs to happen before that point. The tool has to prepare a Windows-like environment, route graphics calls, expose expected filesystem paths, and launch the game process. That makes it an external compatibility wrapper.

## Components

- Profile registry: JSON files describing known games and their launch needs.
- System doctor: checks macOS version, CPU architecture, Rosetta, Wine-compatible runners, Steam installation, and graphics translation options.
- Steam locator: finds Steam libraries and installed app manifests.
- Prefix manager: creates and maintains one isolated Wine prefix per game.
- Runner backend: launches the game through a free Wine or Sikarugir path.
- Log collector: captures runner logs and game stdout/stderr where possible.
- UI layer: later, a native macOS app or menu-bar utility can sit on top of the CLI.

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

## Early Milestones

1. Profile schema and CLI inspection.
2. Steam library/app manifest discovery.
3. Prefix creation and runner detection.
4. Dry-run command generation.
5. Actual launch command.
6. Per-game fixes and known-issue reporting.
7. Native UI.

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
