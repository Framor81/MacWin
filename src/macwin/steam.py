from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from .acf import SteamAppManifest, load_app_manifest
from .prefixes import DEFAULT_PREFIX_ID, get_prefix_status
from .profiles import GameProfile, load_profiles


def find_steam_roots(home: Path | None = None) -> list[Path]:
    base = home or Path.home()
    candidates = [
        base / "Library/Application Support/Steam",
        base / ".steam/steam",
        base / ".local/share/Steam",
    ]

    return [candidate for candidate in candidates if candidate.exists()]


@dataclass(frozen=True)
class SteamAppStatus:
    app_id: int
    installed: bool
    manifest: SteamAppManifest | None


@dataclass(frozen=True)
class ProfileSteamStatus:
    profile: GameProfile
    app_statuses: dict[str, SteamAppStatus]

    @property
    def installed(self) -> bool:
        return any(status.installed for status in self.app_statuses.values())


def steamapps_paths(prefix: Path) -> list[Path]:
    return [
        prefix / "drive_c/Program Files (x86)/Steam/steamapps",
        prefix / "drive_c/Program Files/Steam/steamapps",
    ]


def find_app_manifest(prefix: Path, app_id: int) -> Path | None:
    for steamapps in steamapps_paths(prefix):
        candidate = steamapps / f"appmanifest_{app_id}.acf"
        if candidate.exists():
            return candidate
    return None


def get_app_status(prefix: Path, app_id: int) -> SteamAppStatus:
    manifest_path = find_app_manifest(prefix, app_id)
    if manifest_path is None:
        return SteamAppStatus(app_id=app_id, installed=False, manifest=None)

    return SteamAppStatus(app_id=app_id, installed=True, manifest=load_app_manifest(manifest_path))


def load_prefix_manifests(prefix: Path) -> list[SteamAppManifest]:
    manifests: list[SteamAppManifest] = []
    for steamapps in steamapps_paths(prefix):
        if not steamapps.exists():
            continue
        for manifest_path in sorted(steamapps.glob("appmanifest_*.acf")):
            manifests.append(load_app_manifest(manifest_path))
    return manifests


def get_profile_steam_statuses(
    prefix_id: str = DEFAULT_PREFIX_ID,
    profiles: list[GameProfile] | None = None,
) -> list[ProfileSteamStatus]:
    prefix = get_prefix_status(prefix_id).path
    resolved_profiles = profiles if profiles is not None else load_profiles()
    statuses: list[ProfileSteamStatus] = []

    for profile in resolved_profiles:
        app_statuses = {
            key: get_app_status(prefix, app_id)
            for key, app_id in profile.steam_app_ids.items()
        }
        statuses.append(ProfileSteamStatus(profile=profile, app_statuses=app_statuses))

    return statuses


def format_profile_steam_statuses(
    prefix_id: str,
    statuses: list[ProfileSteamStatus],
) -> str:
    lines = [f"Steam apps: {prefix_id}", "=" * (12 + len(prefix_id))]
    if not statuses:
        lines.append("No profiles found.")
        return "\n".join(lines)

    for profile_status in statuses:
        lines.append("")
        lines.append(profile_status.profile.name)
        lines.append(f"Profile: {profile_status.profile.id}")
        for role, status in profile_status.app_statuses.items():
            lines.append(f"{role} ({status.app_id}): {'installed' if status.installed else 'missing'}")
            if status.manifest is not None:
                lines.append(f"  Name: {status.manifest.name}")
                lines.append(f"  Install dir: {status.manifest.install_dir}")

    return "\n".join(lines)


def format_app_status(status: SteamAppStatus) -> str:
    if not status.installed or status.manifest is None:
        return f"Steam app {status.app_id}: missing"
    return (
        f"Steam app {status.app_id}: installed\n"
        f"Name: {status.manifest.name}\n"
        f"Install dir: {status.manifest.install_dir}\n"
        f"State flags: {status.manifest.state_flags}\n"
        f"Manifest: {status.manifest.path}"
    )
