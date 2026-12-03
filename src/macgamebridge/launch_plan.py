from __future__ import annotations

from dataclasses import dataclass

from .profiles import GameProfile


@dataclass(frozen=True)
class LaunchPlan:
    profile: GameProfile
    steps: list[str]
    constraints: list[str]


def build_launch_plan(profile: GameProfile) -> LaunchPlan:
    steps = [
        "Use a dedicated Windows Steam prefix for this game.",
        "Install or open Windows Steam inside the selected free runner.",
        "Install the owned Steam game inside that Windows Steam environment.",
        "Apply the profile graphics backend preference.",
        "Launch through Steam so Steamworks and ownership checks remain intact.",
        "Collect logs and save any required fixes back into the profile.",
    ]

    constraints = [
        "Do not redistribute game files, Steam files, proprietary DLLs, or cracked executables.",
        "Do not bypass Steam DRM or platform ownership checks.",
        "The macOS Steam client may not install Windows-only depots.",
    ]

    if profile.risk_notes:
        constraints.extend(profile.risk_notes)

    return LaunchPlan(profile=profile, steps=steps, constraints=constraints)


def format_launch_plan(plan: LaunchPlan) -> str:
    profile = plan.profile
    lines = [
        profile.name,
        "=" * len(profile.name),
        f"Profile id: {profile.id}",
        f"Steam app ids: {profile.steam_app_ids}",
        f"Native macOS build listed: {'yes' if profile.native_macos else 'no'}",
        f"Windows requirement: {profile.listed_windows_requirement}",
        f"Preferred runner: {profile.preferred_backend}",
        f"Graphics options: {', '.join(profile.graphics)}",
        "",
        "Launch path:",
    ]

    lines.extend(f"{index}. {step}" for index, step in enumerate(plan.steps, start=1))
    lines.append("")
    lines.append("Constraints:")
    lines.extend(f"- {constraint}" for constraint in plan.constraints)
    return "\n".join(lines)
