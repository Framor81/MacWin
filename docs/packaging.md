# Packaging

The project should stay easy to package because the core app is small and dependency-free.

## What We Package

- Python CLI source.
- Game profile JSON files.
- Documentation.
- Scripts that print setup checks and install guidance.

## What We Do Not Package

- Steam.
- Windows Steam.
- Game binaries.
- Wine prefixes.
- Proprietary DLLs.
- Paid compatibility tools.
- Closed Apple translation components.

## Local Commands

```sh
make test
make doctor
make setup-guide
```

Install the build frontend once, then create a wheel and source archive:

```sh
python3 -m pip install build
make package
```

`make package` uses setuptools, checks the archives for bundled profiles and unexpected runtime/binary content, and writes `dist/SHA256SUMS`. Only source, profiles, and documentation belong in these archives. `.gitignore` is an additional guard, not the package manifest.

## Release Process

1. Run `make test` and build into an empty output directory.
2. Run `python3 scripts/check-release.py dist --write-checksums`.
3. Install the wheel into a clean virtual environment. From outside the checkout, verify `macwin --version`, `macwin profile repentance`, and a dry-run.
4. Review the source tree for personal information and credentials. Never attach a configured wrapper or prefix.
5. Commit the reviewed code, push to GitHub, and wait for CI. The repository workflow tests Python 3.10 and 3.13 on macOS and Linux and checks the installed CLI.
6. Tag the commit and publish the wheel, source archive, and checksums as a prerelease with the notes in `docs/releases`.
7. A successful gameplay check on a fresh Mac is separate from packaging verification. Record hardware, OS, engine, DLC, and mods before promoting the alpha.

MacWin is the released product. Do not call it an official Isaac release or distribute the game's code/assets. External runtimes remain separate downloads from their owners. This release has no signed `.app` or notarized installer and does not require an Apple developer subscription.

## Future Extension Shape

A future macOS app or extension should call the CLI instead of duplicating logic:

```text
macOS UI
  -> MacWin CLI
    -> profiles
    -> diagnostics
    -> prefix manager
    -> runner backend
```

This keeps the UI replaceable and lets the command line remain testable.

## Install Responsibility

External tools should be installed by the user through explicit commands. The extension can show commands, copy commands, or run a command only after a clear confirmation.

The project should never silently install or update system tools.
