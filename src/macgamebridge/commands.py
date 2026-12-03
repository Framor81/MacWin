from __future__ import annotations

import shlex
import os
import plistlib
import signal
import subprocess
import time
from dataclasses import dataclass, replace
from pathlib import Path

from .config import AppPaths, default_app_paths
from .logs import LaunchSummary, latest_log_path, utc_timestamp, write_launch_summary
from .prefixes import DEFAULT_PREFIX_ID, PrefixStatus, get_prefix_status, prefix_path, read_prefix_record
from .profiles import GameProfile
from .runners import Runner
from .runners import select_preferred_runner
from .steam import SteamAppStatus, get_app_status
from .steam_session import ensure_steam_signed_in


@dataclass(frozen=True)
class LaunchCommand:
    env: dict[str, str]
    argv: list[str]
    cwd: Path
    log_path: Path

    def shell_preview(self) -> str:
        env_preview = " ".join(f"{key}={shlex.quote(value)}" for key, value in self.env.items())
        argv_preview = " ".join(shlex.quote(value) for value in self.argv)
        return f"{env_preview} {argv_preview}".strip()


@dataclass(frozen=True)
class DryRunResult:
    profile: GameProfile
    prefix: PrefixStatus
    app_status: SteamAppStatus | None
    command: LaunchCommand | None
    blockers: list[str]
    warnings: list[str]
    runner_name: str | None

    @property
    def ready(self) -> bool:
        return not self.blockers and self.command is not None


@dataclass(frozen=True)
class LaunchResult:
    dry_run: DryRunResult
    summary: LaunchSummary
    summary_path: Path


@dataclass(frozen=True)
class StopResult:
    prefix: PrefixStatus
    wineserver_command: list[str] | None
    terminated_pids: list[int]
    stubborn_pids: list[int]
    errors: list[str]


def primary_steam_app_id(profile: GameProfile) -> int:
    if "base_game" in profile.steam_app_ids:
        return profile.steam_app_ids["base_game"]
    if "game" in profile.steam_app_ids:
        return profile.steam_app_ids["game"]
    return next(iter(profile.steam_app_ids.values()))


def wrapper_wine_bin(prefix_id: str, paths: AppPaths) -> Path | None:
    record = read_prefix_record(prefix_path(prefix_id, paths))
    if record is None or record.wrapper_path is None:
        return None
    return record.wrapper_path / "Contents/SharedSupport/wine/bin/wine"


def wrapper_wineserver_bin(prefix_id: str, paths: AppPaths) -> Path | None:
    wine_bin = wrapper_wine_bin(prefix_id, paths)
    if wine_bin is None:
        return None
    return wine_bin.with_name("wineserver")


def profile_default_executable(profile: GameProfile) -> str | None:
    launch = profile.launch or {}
    value = launch.get("default_executable")
    return value if isinstance(value, str) and value else None


def profile_launch_args(profile: GameProfile) -> list[str]:
    launch = profile.launch or {}
    value = launch.get("arguments")
    if not isinstance(value, list):
        return []
    return [item for item in value if isinstance(item, str)]


def profile_env(profile: GameProfile) -> dict[str, str]:
    """Extra environment variables a profile sets, such as WINEDLLOVERRIDES."""
    value = (profile.launch or {}).get("env")
    return {str(key): str(item) for key, item in value.items()} if isinstance(value, dict) else {}


def profile_renderer(profile: GameProfile) -> str | None:
    launch = profile.launch or {}
    value = launch.get("renderer")
    return value if isinstance(value, str) and value else None


def resolve_default_executable(app_status: SteamAppStatus | None, relative_path: str | None) -> Path | None:
    if relative_path is None or app_status is None or app_status.manifest is None:
        return None
    if not app_status.manifest.install_dir:
        return None

    install_dir = app_status.manifest.path.parent / "common" / app_status.manifest.install_dir
    return install_dir / relative_path


def renderer_path(wrapper_path: Path, renderer: str) -> Path:
    return wrapper_path / "Contents/Frameworks/renderer" / renderer / "wine"


def renderer_env(wrapper_path: Path | None, renderer: str | None) -> dict[str, str]:
    """Mirror the environment Sikarugir's own launcher sets for a renderer.

    WINEDLLPATH_PREPEND puts the renderer's DLLs ahead of Wine's built-in ones.
    Plain WINEDLLPATH is searched after them, so Wine's wined3d won instead.
    """
    if wrapper_path is None or renderer is None:
        return {}

    path = renderer_path(wrapper_path, renderer)
    if not path.exists():
        return {}

    env = {"WINEDLLPATH_PREPEND": str(path)}
    if renderer == "d3dmetal":
        external = path.parent / "external"
        env.update(
            {
                "CX_D3DMETALPATH": str(external),
                "CX_APPLEGPTK_LIBD3DSHARED_PATH": str(external / "libd3dshared.dylib"),
                "CX_APPLEGPT_LIBD3DSHARED_PATH": str(external / "libd3dshared.dylib"),
                "ROSETTA_ADVERTISE_AVX": "1",
            }
        )
    return env


def wrapper_sync_env(wrapper_path: Path) -> dict[str, str]:
    """Copy the wrapper's esync/msync settings, as Sikarugir's launcher does.

    Wine refuses to share one prefix between processes started with and
    without msync, so a game launched without it dies while Steam is open.
    """
    try:
        with (wrapper_path / "Contents/Info.plist").open("rb") as handle:
            settings = plistlib.load(handle)
    except (OSError, plistlib.InvalidFileException):
        return {}
    return {key: "1" for key in ("WINEESYNC", "WINEMSYNC") if settings.get(key) in (1, True, "1")}


def renderer_dyld_path(wrapper_path: Path, renderer: str | None, fallback: Path) -> str:
    paths = []
    if renderer == "d3dmetal":
        paths.append(wrapper_path / "Contents/Frameworks/renderer/d3dmetal/external")
    if renderer == "dxmt":
        paths.append(wrapper_path / "Contents/Frameworks/renderer/dxmt/wine/x86_64-unix")
    paths.append(fallback)
    return ":".join(str(path) for path in paths)


def wine_parent_pids(wine_bin: Path | None) -> list[int]:
    if wine_bin is None:
        return []

    result = subprocess.run(
        ["pgrep", "-f", str(wine_bin)],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode not in (0, 1):
        return []

    pids: list[int] = []
    current_pid = os.getpid()
    for line in result.stdout.splitlines():
        value = line.strip()
        if not value:
            continue
        try:
            pid = int(value)
        except ValueError:
            continue
        if pid != current_pid:
            pids.append(pid)
    return pids


def terminate_pids(pids: list[int], sig: signal.Signals) -> list[int]:
    signaled: list[int] = []
    for pid in pids:
        try:
            os.kill(pid, sig)
            signaled.append(pid)
        except ProcessLookupError:
            continue
        except PermissionError:
            continue
    return signaled


def stop_prefix(
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
    wait_seconds: float = 1.0,
) -> StopResult:
    resolved = paths or default_app_paths()
    prefix = get_prefix_status(prefix_id, resolved)
    wine_bin = wrapper_wine_bin(prefix_id, resolved)
    wineserver_bin = wrapper_wineserver_bin(prefix_id, resolved)
    errors: list[str] = []
    wineserver_command: list[str] | None = None

    if wineserver_bin is not None and wineserver_bin.exists():
        record = read_prefix_record(prefix_path(prefix_id, resolved))
        frameworks = record.wrapper_path / "Contents/Frameworks" if record and record.wrapper_path else None
        env = {**os.environ, "WINEPREFIX": str(prefix.path)}
        if frameworks is not None:
            env["DYLD_FALLBACK_LIBRARY_PATH"] = str(frameworks)
        wineserver_command = [str(wineserver_bin), "-k"]
        try:
            subprocess.run(wineserver_command, env=env, check=False, timeout=10)
        except subprocess.SubprocessError as error:
            errors.append(f"wineserver shutdown failed: {error}")

    parent_pids = wine_parent_pids(wine_bin)
    terminated = terminate_pids(parent_pids, signal.SIGTERM)
    time.sleep(wait_seconds)
    remaining = wine_parent_pids(wine_bin)
    if remaining:
        terminate_pids(remaining, signal.SIGKILL)
        time.sleep(wait_seconds)
    stubborn = wine_parent_pids(wine_bin)

    return StopResult(
        prefix=prefix,
        wineserver_command=wineserver_command,
        terminated_pids=terminated,
        stubborn_pids=stubborn,
        errors=errors,
    )


def build_dry_run(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
    runners: list[Runner] | None = None,
) -> DryRunResult:
    resolved = paths or default_app_paths()
    prefix = get_prefix_status(prefix_id, resolved)
    app_id = primary_steam_app_id(profile)
    app_status = get_app_status(prefix.path, app_id) if prefix.exists else None
    blockers: list[str] = []

    runner_selection = select_preferred_runner(runners)
    preferred_runner = runner_selection.preferred
    if preferred_runner is None:
        blockers.append("No free runner is installed. Install Sikarugir or Wine.")

    if not prefix.exists:
        blockers.append(f"Prefix '{prefix_id}' does not exist.")
    elif prefix.steam_exe is None:
        blockers.append("Windows Steam is missing inside the prefix.")

    if app_status is None:
        blockers.append("Steam app status cannot be checked until the prefix exists.")
    elif not app_status.installed:
        blockers.append(f"Steam app {app_id} is not installed inside the prefix.")

    if blockers or preferred_runner is None or prefix.steam_exe is None:
        return DryRunResult(
            profile=profile,
            prefix=prefix,
            app_status=app_status,
            command=None,
            blockers=blockers,
            warnings=preferred_runner.warnings if preferred_runner else [],
            runner_name=preferred_runner.name if preferred_runner else None,
        )

    log_path = latest_log_path(profile.id, resolved)
    default_executable = resolve_default_executable(app_status, profile_default_executable(profile))
    if default_executable is not None and not default_executable.exists():
        blockers.append(f"Configured executable is missing: {default_executable}")
    renderer = profile_renderer(profile)
    if renderer is not None:
        record = read_prefix_record(prefix_path(prefix_id, resolved))
        if preferred_runner.id != "sikarugir" or record is None or record.wrapper_path is None:
            blockers.append(f"Renderer '{renderer}' requires a Sikarugir wrapper.")
        elif not renderer_path(record.wrapper_path, renderer).exists():
            blockers.append(f"Renderer '{renderer}' is missing from the Sikarugir wrapper.")

    if blockers:
        return DryRunResult(
            profile=profile,
            prefix=prefix,
            app_status=app_status,
            command=None,
            blockers=blockers,
            warnings=preferred_runner.warnings,
            runner_name=preferred_runner.name,
        )

    command = build_launch_command(
        resolved,
        prefix_id,
        prefix,
        preferred_runner,
        app_id,
        log_path,
        default_executable,
        profile_launch_args(profile),
        renderer,
    )
    command = replace(command, env={**command.env, **profile_env(profile)})
    return DryRunResult(
        profile=profile,
        prefix=prefix,
        app_status=app_status,
        command=command,
        blockers=[],
        warnings=preferred_runner.warnings,
        runner_name=preferred_runner.name,
    )


def format_dry_run(result: DryRunResult) -> str:
    lines = [
        f"Dry-run launch: {result.profile.name}",
        "=" * (16 + len(result.profile.name)),
        f"Profile id: {result.profile.id}",
        f"Prefix: {result.prefix.path}",
        f"Prefix ready: {'yes' if result.prefix.ready else 'no'}",
        f"Runner: {result.runner_name or 'none'}",
    ]

    if result.app_status is not None:
        lines.append(f"Steam app installed: {'yes' if result.app_status.installed else 'no'}")

    if result.blockers:
        lines.append("")
        lines.append("Blockers:")
        lines.extend(f"- {blocker}" for blocker in result.blockers)
        if result.warnings:
            lines.append("")
            lines.append("Runner warnings:")
            lines.extend(f"- {warning}" for warning in result.warnings)
        return "\n".join(lines)

    if result.warnings:
        lines.append("")
        lines.append("Runner warnings:")
        lines.extend(f"- {warning}" for warning in result.warnings)

    if result.command is not None:
        lines.append("")
        lines.append("Command:")
        lines.append(result.command.shell_preview())
        lines.append(f"Working directory: {result.command.cwd}")
        lines.append(f"Log path: {result.command.log_path}")

    return "\n".join(lines)


def build_launch_command(
    paths: AppPaths,
    prefix_id: str,
    prefix: PrefixStatus,
    runner: Runner,
    app_id: int,
    log_path: Path,
    executable: Path | None = None,
    launch_args: list[str] | None = None,
    renderer: str | None = None,
) -> LaunchCommand:
    args = launch_args or []
    record = read_prefix_record(prefix_path(prefix_id, paths))
    if runner.id == "sikarugir" and record and record.wrapper_path:
        wine_bin = record.wrapper_path / "Contents/SharedSupport/wine/bin/wine"
        frameworks = record.wrapper_path / "Contents/Frameworks"
        env = {
            "WINEPREFIX": str(prefix.path),
            "DYLD_FALLBACK_LIBRARY_PATH": renderer_dyld_path(record.wrapper_path, renderer, frameworks),
        }
        env.update(wrapper_sync_env(record.wrapper_path))
        env.update(renderer_env(record.wrapper_path, renderer))
        if executable is not None:
            env.update({"SteamAppId": str(app_id), "SteamGameId": str(app_id)})
            return LaunchCommand(
                env=env,
                argv=[str(wine_bin), str(executable), *args],
                cwd=executable.parent,
                log_path=log_path,
            )
        return LaunchCommand(
            env=env,
            argv=[str(wine_bin), str(prefix.steam_exe), "-applaunch", str(app_id)],
            cwd=prefix.path,
            log_path=log_path,
        )

    env = {"WINEPREFIX": str(prefix.path)}
    if executable is not None:
        env.update({"SteamAppId": str(app_id), "SteamGameId": str(app_id)})
        return LaunchCommand(
            env=env,
            argv=[str(runner.path), str(executable), *args],
            cwd=executable.parent,
            log_path=log_path,
        )

    return LaunchCommand(
        env=env,
        argv=[str(runner.path), str(prefix.steam_exe), "-applaunch", str(app_id)],
        cwd=prefix.path,
        log_path=log_path,
    )


def needs_running_steam(profile: GameProfile, command: LaunchCommand) -> bool:
    """Games started directly, not through Steam's -applaunch, need Steam already signed in."""
    steam_required = (profile.launch or {}).get("steam_required", True)
    return bool(steam_required) and "-applaunch" not in command.argv


def launch_profile(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
    runners: list[Runner] | None = None,
    detach: bool = True,
    extra_env: dict[str, str] | None = None,
) -> LaunchResult:
    resolved = paths or default_app_paths()
    dry_run = build_dry_run(profile, prefix_id, resolved, runners)
    app_id = primary_steam_app_id(profile)

    blockers = list(dry_run.blockers)
    command = dry_run.command
    if dry_run.ready and command is not None and needs_running_steam(profile, command):
        blocker = ensure_steam_signed_in(
            dry_run.prefix.path,
            command.argv[0],
            dry_run.prefix.steam_exe,
            command.env,
            command.log_path.with_name("steam.log"),
        )
        if blocker is not None:
            blockers.append(blocker)

    if blockers or command is None:
        summary = LaunchSummary(
            profile_id=profile.id,
            prefix_id=prefix_id,
            runner=dry_run.runner_name or "none",
            app_id=app_id,
            command=[],
            cwd=str(dry_run.prefix.path),
            log_path=str(latest_log_path(profile.id, resolved)),
            started_at=utc_timestamp(),
            process_id=None,
            status="blocked",
            blockers=blockers,
        )
        summary_path = write_launch_summary(summary, resolved)
        return LaunchResult(dry_run=dry_run, summary=summary, summary_path=summary_path)

    dry_run.command.log_path.parent.mkdir(parents=True, exist_ok=True)
    log_file = dry_run.command.log_path.open("wb")
    process = subprocess.Popen(
        dry_run.command.argv,
        cwd=dry_run.command.cwd,
        env={**os.environ, **dry_run.command.env, **(extra_env or {})},
        stdout=log_file,
        stderr=subprocess.STDOUT,
        start_new_session=detach,
    )
    log_file.close()

    summary = LaunchSummary(
        profile_id=profile.id,
        prefix_id=prefix_id,
        runner=dry_run.runner_name or "unknown",
        app_id=app_id,
        command=dry_run.command.argv,
        cwd=str(dry_run.command.cwd),
        log_path=str(dry_run.command.log_path),
        started_at=utc_timestamp(),
        process_id=process.pid,
        status="started",
        blockers=[],
    )
    summary_path = write_launch_summary(summary, resolved)
    return LaunchResult(dry_run=dry_run, summary=summary, summary_path=summary_path)


def format_launch_result(result: LaunchResult) -> str:
    lines = [
        f"Launch: {result.dry_run.profile.name}",
        "=" * (8 + len(result.dry_run.profile.name)),
        f"Status: {result.summary.status}",
        f"Runner: {result.summary.runner}",
        f"App id: {result.summary.app_id}",
        f"Process id: {result.summary.process_id if result.summary.process_id else 'none'}",
        f"Log: {result.summary.log_path}",
        f"Summary: {result.summary_path}",
    ]

    if result.summary.blockers:
        lines.append("")
        lines.append("Blockers:")
        lines.extend(f"- {blocker}" for blocker in result.summary.blockers)

    return "\n".join(lines)


def format_stop_result(result: StopResult) -> str:
    lines = [
        f"Stop prefix: {result.prefix.id}",
        "=" * (13 + len(result.prefix.id)),
        f"Prefix: {result.prefix.path}",
    ]

    if result.wineserver_command is not None:
        lines.append(f"Wineserver: {' '.join(shlex.quote(part) for part in result.wineserver_command)}")
    else:
        lines.append("Wineserver: unavailable")

    if result.terminated_pids:
        joined = ", ".join(str(pid) for pid in result.terminated_pids)
        lines.append(f"Signaled parent wine processes: {joined}")
    else:
        lines.append("Signaled parent wine processes: none")

    if result.stubborn_pids:
        joined = ", ".join(str(pid) for pid in result.stubborn_pids)
        lines.append(f"Still stuck after SIGKILL: {joined}")
        lines.append("These are likely in uninterruptible macOS wait and may require logout or restart.")
    else:
        lines.append("Still stuck after SIGKILL: none")

    if result.errors:
        lines.append("")
        lines.append("Errors:")
        lines.extend(f"- {error}" for error in result.errors)

    return "\n".join(lines)
