# Login Model

> Historical design note from before MacWin became a Mac app (0.2.0). The current design is in [architecture.md](../architecture.md).

The project should not collect, store, proxy, or inspect Steam credentials.

## User Flow

1. The tool creates or opens a dedicated Windows Steam prefix.
2. Windows Steam launches inside the free compatibility runner.
3. The user signs in directly inside Steam.
4. Steam Guard, two-factor prompts, and account sessions are handled by Steam.
5. The tool stores only local non-secret metadata, such as profile id, prefix path, and selected runner.

## What The Tool Stores

- Game profile id.
- Prefix path.
- Runner id.
- Last launch status.
- Non-secret compatibility settings.
- Log file paths.

## What The Tool Never Stores

- Steam username.
- Steam password.
- Steam Guard code.
- Steam session tokens.
- Steam cookies.
- Payment details.
- Game binaries.

## Why This Matters

Steam login is a security boundary. Keeping login inside Steam reduces risk and keeps the project focused on compatibility orchestration rather than account handling.
