from __future__ import annotations

import json
import platform
import shutil
import subprocess
from dataclasses import asdict, dataclass

from .runners import discover_runners
from .runners import select_preferred_runner
from .steam import find_steam_roots


@dataclass(frozen=True)
class Diagnostic:
    name: str
    status: str
    detail: str


def rosetta_installed() -> bool | None:
    if platform.machine() != "arm64":
        return None

    try:
        result = subprocess.run(
            ["/usr/sbin/pkgutil", "--pkg-info", "com.apple.pkg.RosettaUpdateAuto"],
            check=False,
            capture_output=True,
            text=True,
        )
    except OSError:
        return False

    return result.returncode == 0


def collect_diagnostics() -> list[Diagnostic]:
    diagnostics = [
        Diagnostic("macOS", "info", platform.mac_ver()[0] or "unknown"),
        Diagnostic("CPU", "info", platform.machine() or "unknown"),
    ]

    rosetta = rosetta_installed()
    if rosetta is not None:
        diagnostics.append(
            Diagnostic(
                "Rosetta",
                "ok" if rosetta else "missing",
                "installed" if rosetta else "not installed",
            )
        )

    diagnostics.append(
        Diagnostic(
            "open",
            "ok" if shutil.which("open") else "missing",
            "macOS app launcher found" if shutil.which("open") else "required macOS command not found",
        )
    )

    runners = discover_runners()
    if runners:
        selection = select_preferred_runner(runners)
        detail = f"{selection.preferred.name} preferred; detected {', '.join(runner.name for runner in runners)}"
        diagnostics.append(Diagnostic("Runner", "ok", detail))
    else:
        diagnostics.append(Diagnostic("Runner", "missing", "install a free Wine or Sikarugir runner"))

    steam_roots = find_steam_roots()
    if steam_roots:
        diagnostics.append(Diagnostic("Steam", "ok", f"{len(steam_roots)} likely root found"))
    else:
        diagnostics.append(Diagnostic("Steam", "missing", "no local Steam root found"))

    return diagnostics


def format_diagnostics(diagnostics: list[Diagnostic]) -> str:
    lines = ["System doctor", "============="]
    for diagnostic in diagnostics:
        lines.append(f"{diagnostic.name}: {diagnostic.status} ({diagnostic.detail})")
    return "\n".join(lines)


def diagnostics_to_json(diagnostics: list[Diagnostic]) -> str:
    return json.dumps(
        {"diagnostics": [asdict(diagnostic) for diagnostic in diagnostics]},
        indent=2,
        sort_keys=True,
    )
