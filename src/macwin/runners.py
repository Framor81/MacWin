from __future__ import annotations

import shutil
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Runner:
    id: str
    name: str
    path: Path
    free: bool
    preference: int
    user_facing: bool
    warnings: list[str]


@dataclass(frozen=True)
class RunnerSelection:
    runners: list[Runner]
    preferred: Runner | None

    @property
    def available(self) -> bool:
        return self.preferred is not None


def discover_runners() -> list[Runner]:
    runners: list[Runner] = []

    sikarugir_paths = [
        Path("/Applications/Sikarugir Creator.app"),
        Path.home() / "Applications/Sikarugir Creator.app",
    ]
    for sikarugir in sikarugir_paths:
        if sikarugir.exists():
            runners.append(
                Runner(
                    id="sikarugir",
                    name="Sikarugir",
                    path=sikarugir,
                    free=True,
                    preference=10,
                    user_facing=True,
                    warnings=[],
                )
            )
            break

    wine = shutil.which("wine")
    if wine:
        runners.append(
            Runner(
                id="wine",
                name="Wine",
                path=Path(wine),
                free=True,
                preference=20,
                user_facing=False,
                warnings=[
                    "Wine Stable may require a manual Gatekeeper approval on macOS.",
                    "Use Sikarugir when you want a more Mac-friendly wrapper flow.",
                ],
            )
        )

    return sort_runners(runners)


def sort_runners(runners: list[Runner]) -> list[Runner]:
    return sorted(runners, key=lambda runner: runner.preference)


def select_preferred_runner(runners: list[Runner] | None = None) -> RunnerSelection:
    discovered = sort_runners(runners if runners is not None else discover_runners())
    return RunnerSelection(runners=discovered, preferred=discovered[0] if discovered else None)


def format_runner_selection(selection: RunnerSelection) -> str:
    if selection.preferred is None:
        return "Preferred runner: none"

    lines = [
        f"Preferred runner: {selection.preferred.name}",
        f"Path: {selection.preferred.path}",
        f"Friend-facing wrapper: {'yes' if selection.preferred.user_facing else 'no'}",
    ]
    for warning in selection.preferred.warnings:
        lines.append(f"Warning: {warning}")
    return "\n".join(lines)
