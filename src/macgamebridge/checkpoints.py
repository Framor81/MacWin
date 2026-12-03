from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class Checkpoint:
    id: str
    name: str
    command: str
    pass_condition: str
    proves: str


def project_checkpoints() -> list[Checkpoint]:
    return [
        Checkpoint(
            id="cp01",
            name="Scaffold health",
            command="make test",
            pass_condition="All tests pass.",
            proves="The CLI package, profile loader, and free-tooling model still work.",
        ),
        Checkpoint(
            id="cp02",
            name="Machine readiness",
            command="make doctor",
            pass_condition="Steam and Rosetta are detected, and missing free runners are reported.",
            proves="The app can explain what this Mac still needs before launch work.",
        ),
        Checkpoint(
            id="cp03",
            name="Free setup guide",
            command="make setup-guide",
            pass_condition="Only free tooling is listed.",
            proves="The project remains aligned with the no-payment rule.",
        ),
        Checkpoint(
            id="cp04",
            name="Local state",
            command="PYTHONPATH=src python3 -m macgamebridge state",
            pass_condition="The app support, prefix, log, and cache directories are shown.",
            proves="The tool has a predictable place to store non-secret local data.",
        ),
        Checkpoint(
            id="cp05",
            name="Prefix status",
            command="PYTHONPATH=src python3 -m macgamebridge prefix status steam-main",
            pass_condition="A missing or ready prefix is reported without crashing.",
            proves="The tool can reason about a Windows Steam environment.",
        ),
        Checkpoint(
            id="cp06",
            name="Dry-run launch",
            command="PYTHONPATH=src python3 -m macgamebridge launch dry-run repentance",
            pass_condition="A launch command or precise blocker is shown.",
            proves="The tool can build the launch path before starting a game.",
        ),
        Checkpoint(
            id="cp07",
            name="Prefix create",
            command="PYTHONPATH=src python3 -m macgamebridge prefix create steam-main",
            pass_condition="A prefix directory and non-secret metadata file are created.",
            proves="The tool can create local state without installing Steam or launching Wine.",
        ),
        Checkpoint(
            id="cp08",
            name="Prefix list",
            command="PYTHONPATH=src python3 -m macgamebridge prefix list",
            pass_condition="Recorded prefixes and Windows Steam readiness are shown.",
            proves="The tool can report local prefix metadata for future UI screens.",
        ),
        Checkpoint(
            id="cp09",
            name="Steam bootstrap plan",
            command="PYTHONPATH=src python3 -m macgamebridge steam bootstrap-plan",
            pass_condition="A manual Windows Steam setup plan or precise blockers are shown.",
            proves="The tool can guide Steam setup without downloading, installing, or launching anything.",
        ),
        Checkpoint(
            id="cp10",
            name="Steam app detection",
            command="PYTHONPATH=src python3 -m macgamebridge steam apps steam-main",
            pass_condition="Profile Steam app ids are reported as installed or missing.",
            proves="The tool can inspect Windows Steam manifests without launching Steam.",
        ),
        Checkpoint(
            id="cp11",
            name="Doctor JSON output",
            command="PYTHONPATH=src python3 -m macgamebridge doctor --json",
            pass_condition="Diagnostics are emitted as stable JSON.",
            proves="The future UI can consume machine status without parsing human text.",
        ),
        Checkpoint(
            id="cp12",
            name="Launch run",
            command="PYTHONPATH=src python3 -m macgamebridge launch run repentance",
            pass_condition="Launch starts and writes local log plus summary JSON.",
            proves="The tool can start a Steam game without uploading logs or storing credentials.",
        ),
    ]


def format_checkpoints() -> str:
    lines = ["Engineering checkpoints", "=======================", ""]
    for checkpoint in project_checkpoints():
        lines.append(f"{checkpoint.id}: {checkpoint.name}")
        lines.append(f"Command: {checkpoint.command}")
        lines.append(f"Pass: {checkpoint.pass_condition}")
        lines.append(f"Proves: {checkpoint.proves}")
        lines.append("")
    return "\n".join(lines).rstrip()
