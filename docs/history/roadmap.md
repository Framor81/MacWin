# Roadmap

> Historical design note from before MacWin became a Mac app (0.2.0). The current design is in [architecture.md](../architecture.md).

## Milestone 1: Scaffolding

- Dependency-free Python CLI.
- Game profile registry.
- System doctor.
- Steam root discovery.
- Free runner discovery.
- Launch planning output.
- Free install guidance.
- Engineering checkpoint list.
- Local app-state path reporting.
- Prefix status reporting.
- Steam manifest parser.
- Dry-run launch blocker reporting.

## Milestone 2: Prefix Planning

- Choose a per-game prefix location.
- Create prefix directories. Done for `steam-main`.
- Store local, non-secret config. Done for prefix metadata.
- Build dry-run launch commands.
- Add file-based local config for selected runner and prefix paths. Started with prefix metadata.

## Milestone 3: Windows Steam Flow

- Detect or create a Windows Steam prefix.
- Plan Windows Steam bootstrap without automatic install. Done.
- Prefer Sikarugir when available and Wine as fallback. Done.
- Open Windows Steam in the selected runner.
- Record whether the target Steam app appears installed.
- Keep all ownership checks inside Steam.
- Keep Steam login entirely inside the Steam UI.

## Milestone 4: Game Launch

- Launch selected app through Steam.
- Capture logs.
- Surface common failures with clear next steps.
- Persist known working settings per profile.

## Milestone 5: macOS App

- Build a small native or webview UI over the CLI.
- Show supported games, runner status, and launch actions.
- Keep advanced logs accessible without making the main UI noisy.
