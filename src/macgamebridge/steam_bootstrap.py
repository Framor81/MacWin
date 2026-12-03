from __future__ import annotations

from dataclasses import dataclass

from .config import AppPaths
from .prefixes import DEFAULT_PREFIX_ID, PrefixStatus, get_prefix_status
from .runners import Runner, select_preferred_runner


WINDOWS_STEAM_DOWNLOAD_URL = "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe"


@dataclass(frozen=True)
class SteamBootstrapPlan:
    prefix: PrefixStatus
    runners: list[Runner]
    preferred_runner: Runner | None
    blockers: list[str]
    warnings: list[str]
    manual_steps: list[str]

    @property
    def ready_for_manual_install(self) -> bool:
        return not self.blockers


def build_steam_bootstrap_plan(
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
    runners: list[Runner] | None = None,
) -> SteamBootstrapPlan:
    prefix = get_prefix_status(prefix_id, paths)
    runner_selection = select_preferred_runner(runners)
    available_runners = runner_selection.runners
    preferred_runner = runner_selection.preferred
    blockers: list[str] = []

    if not prefix.exists:
        blockers.append(f"Prefix '{prefix_id}' does not exist. Create it with `macgamebridge prefix create {prefix_id}`.")

    if preferred_runner is None:
        blockers.append("No free runner detected. Install Sikarugir or Wine first.")

    if prefix.steam_exe is not None:
        blockers.append("Windows Steam is already detected inside this prefix.")

    manual_steps = build_manual_steps(preferred_runner)

    return SteamBootstrapPlan(
        prefix=prefix,
        runners=available_runners,
        preferred_runner=preferred_runner,
        blockers=blockers,
        warnings=preferred_runner.warnings if preferred_runner else [],
        manual_steps=manual_steps,
    )


def build_manual_steps(preferred_runner: Runner | None) -> list[str]:
    if preferred_runner is not None and preferred_runner.id == "sikarugir":
        return [
            "In Sikarugir Creator, click Download Template.",
            "Click Change under No engine selected.",
            "Install or select the latest available Sikarugir Wine engine.",
            "Click Create and name the wrapper MacWin.",
            "Save the wrapper under ~/Applications/Sikarugir.",
            "Open the created MacWin wrapper configuration.",
            "Choose Install Software, then Choose Setup Executable.",
            f"Select the Windows Steam installer at {WINDOWS_STEAM_DOWNLOAD_URL} if it has not been downloaded yet.",
            "Sign in directly inside Windows Steam.",
            "Install owned Steam games from inside Windows Steam.",
        ]

    return [
        "Download Windows Steam manually from Valve.",
        f"Installer URL: {WINDOWS_STEAM_DOWNLOAD_URL}",
        "Place the installer somewhere local, such as Downloads.",
        "Open the installer through the selected free runner using this prefix.",
        "Sign in directly inside Windows Steam.",
        "Install owned Steam games from inside Windows Steam.",
    ]


def format_steam_bootstrap_plan(plan: SteamBootstrapPlan) -> str:
    lines = [
        f"Steam bootstrap plan: {plan.prefix.id}",
        "=" * (22 + len(plan.prefix.id)),
        f"Prefix: {plan.prefix.path}",
        f"Prefix exists: {'yes' if plan.prefix.exists else 'no'}",
        f"Windows Steam detected: {'yes' if plan.prefix.steam_exe else 'no'}",
        f"Free runners detected: {', '.join(runner.name for runner in plan.runners) if plan.runners else 'none'}",
        f"Preferred runner: {plan.preferred_runner.name if plan.preferred_runner else 'none'}",
        "",
    ]

    if plan.warnings:
        lines.append("Runner warnings:")
        lines.extend(f"- {warning}" for warning in plan.warnings)
        lines.append("")

    if plan.blockers:
        lines.append("Blockers:")
        lines.extend(f"- {blocker}" for blocker in plan.blockers)
        lines.append("")

    lines.append("Manual setup plan:")
    lines.extend(f"{index}. {step}" for index, step in enumerate(plan.manual_steps, start=1))
    lines.append("")
    lines.append("This command does not download, install, launch, or store Steam credentials.")
    return "\n".join(lines)
