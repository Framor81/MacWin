from __future__ import annotations

import platform
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class ToolRequirement:
    id: str
    name: str
    purpose: str
    required: bool
    install_commands: list[str]
    check_commands: list[str]
    app_paths: list[Path]
    notes: list[str]
    source_url: str

    def installed(self) -> bool:
        if self.id == "rosetta":
            return rosetta_installed()

        command_found = any(shutil.which(command) for command in self.check_commands)
        app_found = any(path.exists() for path in self.app_paths)
        return command_found or app_found


def rosetta_installed() -> bool:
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


def free_tool_requirements() -> list[ToolRequirement]:
    requirements = [
        ToolRequirement(
            id="homebrew",
            name="Homebrew",
            purpose="Installs free macOS command line tools and casks.",
            required=False,
            install_commands=[
                '/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
            ],
            check_commands=["brew"],
            app_paths=[],
            notes=["Used as the easiest supported install channel, but not bundled."],
            source_url="https://brew.sh/",
        ),
        ToolRequirement(
            id="sikarugir",
            name="Sikarugir",
            purpose="Creates free Wine wrapper apps and bottles for macOS.",
            required=False,
            install_commands=[
                "brew trust Sikarugir-App/sikarugir",
                "brew install --cask Sikarugir-App/sikarugir/sikarugir",
            ],
            check_commands=[],
            app_paths=[
                Path("/Applications/Sikarugir Creator.app"),
                Path.home() / "Applications/Sikarugir Creator.app",
            ],
            notes=[
                "Default wrapper path for the Isaac setup; includes its own Wine engine.",
                "Preferred for friends because it gives a more Mac-like wrapper flow.",
                "Used instead of a Windows VM.",
            ],
            source_url="https://github.com/Sikarugir-App/Sikarugir",
        ),
        ToolRequirement(
            id="wine",
            name="Wine",
            purpose="Runs Windows applications by translating Windows API calls on macOS.",
            required=False,
            install_commands=["brew install --cask wine-stable"],
            check_commands=["wine", "wine64"],
            app_paths=[],
            notes=[
                "Standalone fallback; not needed separately with a Sikarugir engine.",
                "May require manual Gatekeeper approval on macOS.",
                "Kept as the fallback when Sikarugir is unavailable.",
            ],
            source_url="https://www.winehq.org/",
        ),
        ToolRequirement(
            id="winetricks",
            name="Winetricks",
            purpose="Applies Wine workarounds, runtime installs, and DLL override settings.",
            required=False,
            install_commands=["brew install winetricks"],
            check_commands=["winetricks"],
            app_paths=[],
            notes=["Optional, used only for game-specific fixes."],
            source_url="https://github.com/Winetricks/winetricks",
        ),
    ]

    if platform.machine() == "arm64":
        requirements.insert(
            1,
            ToolRequirement(
                id="rosetta",
                name="Rosetta 2",
                purpose="Runs x86_64 code on Apple Silicon Macs.",
                required=True,
                install_commands=["/usr/sbin/softwareupdate --install-rosetta --agree-to-license"],
                check_commands=[],
                app_paths=[],
                notes=["Apple Silicon only. The doctor command checks whether it is installed."],
                source_url="https://support.apple.com/",
            ),
        )

    return requirements


def format_tooling_plan() -> str:
    lines = [
        "Free tooling plan",
        "=================",
        "This project does not require a Windows VM or paid compatibility product.",
        "Install Sikarugir with a Wine engine, or use standalone Wine as a fallback.",
        "",
        "Install commands:",
    ]

    for requirement in free_tool_requirements():
        label = "required" if requirement.required else "optional"
        status = "installed" if requirement.installed() else "missing"
        lines.append("")
        lines.append(f"{requirement.name}: {label}, {status}")
        lines.append(f"Purpose: {requirement.purpose}")
        for command in requirement.install_commands:
            lines.append(f"  {command}")
        if requirement.notes:
            for note in requirement.notes:
                lines.append(f"Note: {note}")

    return "\n".join(lines)
