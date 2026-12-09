# Engineering Plan

> Historical design note from before MacWin became a Mac app (0.2.0). The current design is in [architecture.md](../architecture.md).

This plan tracks the build from scaffold to a friend-testable trial app. It is written from the engineering side, not the end-user side.

## Phase 1: Foundation

Status: in progress.

1. Keep the core package dependency-free.
2. Keep all launch and compatibility logic in testable Python modules.
3. Maintain game profiles as JSON.
4. Add checkpoint commands that prove current project health.
5. Add local app-state path resolution without storing secrets.
6. Add prefix status detection.
7. Add Steam manifest parsing.
8. Add dry-run launch generation.

Current checkpoint command:

```sh
make checkpoints
```

## Phase 2: Prefix Bootstrap

Status: active.

1. Add `prefix create steam-main`.
2. Create only directories and metadata first.
3. Add a guarded `steam bootstrap` command.
4. Open Windows Steam installer through Wine or Sikarugir only after explicit user action.
5. Keep Steam login inside Steam.
6. Save local non-secret prefix records.

Current status: `prefix create steam-main`, `prefix list`, and `steam bootstrap-plan` are implemented and verified. The next task is Steam app detection from prefix manifests.

## Phase 3: Windows Steam Detection

Status: planned.

1. Detect Windows Steam executable inside a prefix.
2. Detect `steamapps` directories.
3. Parse app manifests.
4. Map installed app ids back to game profiles.
5. Report DLC app ids separately from base game app ids.

## Phase 4: Launch

Status: planned.

1. Build dry-run commands.
2. Validate blockers before launch.
3. Add real launch command.
4. Stream Wine output to local logs.
5. Write a launch summary JSON file.
6. Never upload logs automatically.

## Phase 5: Fix Model

Status: planned.

1. Extend profile schema with fix declarations.
2. Support Steam launch options.
3. Support environment variables.
4. Support Winetricks verbs.
5. Support manual fix instructions.
6. Apply fixes only through explicit commands.
7. Back up touched local config files before edits.

## Phase 6: Trial UI

Status: planned.

1. Add stable JSON output for all UI-facing commands.
2. Build a lightweight UI wrapper over the CLI.
3. Prefer Tauri if a packaged app is needed.
4. Keep the CLI usable without the UI.
5. Package source and an unsigned app for friends.

## Phase 7: Friend Trial

Status: planned.

1. Add a friend-trial guide.
2. Package a source zip.
3. Package an unsigned app only after the CLI path works.
4. Include privacy notes.
5. Include known limitations.
6. Include manual log sharing instructions.
