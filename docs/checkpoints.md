# Engineering Checkpoints

> Historical engineering notes. Some commands here (`state`, `tooling`, `checkpoints`, `steam bootstrap-plan`) were removed after 0.1.0a2; run `macwin --help` for the current ones.

Use these checkpoints to check back in without needing to remember the whole project state.

You can list them from the CLI:

```sh
make checkpoints
```

## CP01: Scaffold Health

```sh
make test
```

Pass condition: all tests pass.

This proves the current package, profile loader, free-tooling model, and launch planning code still work.

## CP02: Machine Readiness

```sh
make doctor
```

Pass condition: Steam and Rosetta are detected, and missing free runners are reported clearly.

This proves the app can explain what the current Mac still needs.

## CP03: Free Setup Guide

```sh
make setup-guide
```

Pass condition: only free tooling is listed.

This proves the project remains aligned with the no-payment rule.

## CP04: Local State

```sh
PYTHONPATH=src python3 -m macwin state
```

Pass condition: app support, prefix, log, and cache directories are shown.

This proves the app has predictable non-secret storage.

## CP05: Prefix Status

```sh
PYTHONPATH=src python3 -m macwin prefix status steam-main
```

Pass condition: a missing or ready prefix is reported without crashing.

This proves the app can reason about a Windows Steam environment.

## CP06: Dry-Run Launch

```sh
PYTHONPATH=src python3 -m macwin launch dry-run repentance
```

Pass condition: a launch command or precise blocker is shown.

This proves the app can build the launch path before starting a game.

## CP07: Prefix Create

```sh
PYTHONPATH=src python3 -m macwin prefix create steam-main
```

Pass condition: a prefix directory and non-secret metadata file are created.

This proves the tool can create local state without installing Steam or launching Wine.

## CP08: Prefix List

```sh
PYTHONPATH=src python3 -m macwin prefix list
```

Pass condition: recorded prefixes and Windows Steam readiness are shown.

This proves the tool can report local prefix metadata for future UI screens.

## CP09: Steam Bootstrap Plan

```sh
PYTHONPATH=src python3 -m macwin steam bootstrap-plan
```

Pass condition: a manual Windows Steam setup plan or precise blockers are shown.

This proves the tool can guide Steam setup without downloading, installing, or launching anything.

## CP10: Steam App Detection

```sh
PYTHONPATH=src python3 -m macwin steam apps steam-main
```

Pass condition: profile Steam app ids are reported as installed or missing.

This proves the tool can inspect Windows Steam manifests without launching Steam.

## CP11: Doctor JSON Output

```sh
PYTHONPATH=src python3 -m macwin doctor --json
```

Pass condition: diagnostics are emitted as stable JSON.

This proves the future UI can consume machine status without parsing human text.

## CP12: Launch Run

```sh
PYTHONPATH=src python3 -m macwin launch run repentance
```

Pass condition: launch starts and writes local log plus summary JSON.

This proves the tool can start a Steam game without uploading logs or storing credentials.
