from __future__ import annotations

import argparse
from pathlib import Path

from . import __version__
from .checkpoints import format_checkpoints
from .commands import (
    build_dry_run,
    format_dry_run,
    format_launch_result,
    format_stop_result,
    launch_profile,
    profile_renderer,
    stop_prefix,
)
from .config import format_app_state
from .diagnose import analyze_log, format_diagnosis, run_diagnose
from .doctor import collect_diagnostics, diagnostics_to_json, format_diagnostics
from .fixes import apply_fixes, format_fixes, plan_fixes, undo_fixes
from .launch_plan import build_launch_plan, format_launch_plan
from .prefixes import (
    DEFAULT_PREFIX_ID,
    attach_sikarugir_wrapper,
    create_prefix,
    format_prefix_list,
    format_prefix_record,
    format_prefix_status,
    get_prefix_status,
    list_prefix_records,
)
from .profiles import find_profile, load_profiles
from .logs import latest_summary_path, read_launch_summary
from .steam_bootstrap import build_steam_bootstrap_plan, format_steam_bootstrap_plan
from .steam import find_steam_roots, format_profile_steam_statuses, get_profile_steam_statuses
from .tooling import format_tooling_plan


def print_profiles() -> None:
    for profile in load_profiles():
        app_ids = ", ".join(f"{key}: {value}" for key, value in profile.steam_app_ids.items())
        print(f"{profile.id}: {profile.name} ({app_ids})")


def print_profile(profile_id: str) -> None:
    profile = find_profile(profile_id)
    print(profile.to_json())


def print_doctor(json_output: bool = False) -> None:
    diagnostics = collect_diagnostics()
    print(diagnostics_to_json(diagnostics) if json_output else format_diagnostics(diagnostics))


def print_plan(profile_id: str) -> None:
    print(format_launch_plan(build_launch_plan(find_profile(profile_id))))


def print_steam_paths() -> None:
    roots = find_steam_roots()
    if not roots:
        print("No Steam roots found.")
        return

    for root in roots:
        print(root)


def print_tooling() -> None:
    print(format_tooling_plan())


def print_checkpoints() -> None:
    print(format_checkpoints())


def print_state() -> None:
    print(format_app_state())


def print_prefix_status(prefix_id: str) -> None:
    print(format_prefix_status(get_prefix_status(prefix_id)))


def print_prefix_create(prefix_id: str, runner_id: str | None) -> None:
    print(format_prefix_record(create_prefix(prefix_id, runner_id=runner_id)))


def print_prefix_list() -> None:
    print(format_prefix_list(list_prefix_records()))


def print_prefix_attach_sikarugir(prefix_id: str, wrapper_path: str | None) -> None:
    resolved_wrapper = Path(wrapper_path).expanduser() if wrapper_path else None
    print(format_prefix_record(attach_sikarugir_wrapper(prefix_id, resolved_wrapper)))


def print_launch_dry_run(profile_id: str, prefix_id: str) -> None:
    print(format_dry_run(build_dry_run(find_profile(profile_id), prefix_id)))


def print_launch(profile_id: str, prefix_id: str) -> None:
    print(format_launch_result(launch_profile(find_profile(profile_id), prefix_id)))


def print_launch_summary(profile_id: str) -> None:
    summary = read_launch_summary(profile_id)
    if summary is None:
        print(f"No launch summary found at {latest_summary_path(profile_id)}")
        return
    import json

    print(json.dumps(summary, indent=2, sort_keys=True))


def print_diagnose(profile_id: str, prefix_id: str, seconds: float, log: str | None) -> None:
    profile = find_profile(profile_id)
    if log is not None:
        log_path = Path(log).expanduser()
        diagnosis = analyze_log(log_path.read_text(encoding="utf-8", errors="replace"), profile_renderer(profile))
    else:
        diagnosis, log_path = run_diagnose(profile, prefix_id, seconds)
    print(format_diagnosis(profile.name, diagnosis, log_path))


def print_launch_stop(prefix_id: str) -> None:
    print(format_stop_result(stop_prefix(prefix_id)))


def print_fixes_plan(profile_id: str, prefix_id: str) -> None:
    print(format_fixes(plan_fixes(find_profile(profile_id), prefix_id)))


def print_fixes_apply(profile_id: str, prefix_id: str, fix_id: str | None = None) -> None:
    print(apply_fixes(find_profile(profile_id), prefix_id, fix_id=fix_id))


def print_fixes_undo(profile_id: str, prefix_id: str, fix_id: str | None = None) -> None:
    print(undo_fixes(find_profile(profile_id), prefix_id, fix_id=fix_id))


def print_steam_bootstrap_plan(prefix_id: str) -> None:
    print(format_steam_bootstrap_plan(build_steam_bootstrap_plan(prefix_id)))


def print_steam_apps(prefix_id: str) -> None:
    print(format_profile_steam_statuses(prefix_id, get_profile_steam_statuses(prefix_id)))


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="macwin")
    parser.add_argument("--version", action="version", version=f"MacWin {__version__}")
    subparsers = parser.add_subparsers(dest="command", required=True)

    subparsers.add_parser("list", help="List supported game profiles.")

    profile = subparsers.add_parser("profile", help="Print a profile as JSON.")
    profile.add_argument("profile_id", help="Profile id, for example repentance.")

    doctor = subparsers.add_parser("doctor", help="Check local compatibility prerequisites.")
    doctor.add_argument("--json", action="store_true", help="Print machine-readable JSON.")
    subparsers.add_parser("steam-paths", help="Find likely Steam library roots.")

    steam = subparsers.add_parser("steam", help="Inspect or plan Windows Steam setup.")
    steam_subparsers = steam.add_subparsers(dest="steam_command", required=True)
    steam_bootstrap = steam_subparsers.add_parser(
        "bootstrap-plan",
        help="Show a guarded Windows Steam setup plan.",
    )
    steam_bootstrap.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    steam_apps = steam_subparsers.add_parser("apps", help="Show Steam app install status for profiles.")
    steam_apps.add_argument("prefix_id", nargs="?", default=DEFAULT_PREFIX_ID)

    subparsers.add_parser("tooling", help="Show the free external tooling plan.")
    subparsers.add_parser("checkpoints", help="Show engineering checkpoints.")
    subparsers.add_parser("state", help="Show local non-secret app state paths.")

    fixes = subparsers.add_parser("fixes", help="Plan or apply compatibility fixes.")
    fixes_subparsers = fixes.add_subparsers(dest="fixes_command", required=True)
    fixes_plan = fixes_subparsers.add_parser("plan", help="Show available fixes.")
    fixes_plan.add_argument("profile_id", help="Profile id, for example repentance.")
    fixes_plan.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    fixes_apply = fixes_subparsers.add_parser("apply", help="Apply reversible fixes.")
    fixes_apply.add_argument("profile_id", help="Profile id, for example repentance.")
    fixes_apply.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    fixes_apply.add_argument("--fix-id", help="Apply only this fix; required for experimental renderers.")
    fixes_undo = fixes_subparsers.add_parser("undo", help="Undo reversible fixes.")
    fixes_undo.add_argument("profile_id", help="Profile id, for example repentance.")
    fixes_undo.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    fixes_undo.add_argument("--fix-id", help="Undo only this fix.")

    prefix = subparsers.add_parser("prefix", help="Inspect or manage prefixes.")
    prefix_subparsers = prefix.add_subparsers(dest="prefix_command", required=True)
    prefix_create = prefix_subparsers.add_parser("create", help="Create a local prefix record.")
    prefix_create.add_argument("prefix_id", nargs="?", default=DEFAULT_PREFIX_ID)
    prefix_create.add_argument("--runner", default=None, help="Optional runner id for this prefix.")
    prefix_attach = prefix_subparsers.add_parser("attach-sikarugir", help="Attach a Sikarugir wrapper to a prefix.")
    prefix_attach.add_argument("prefix_id", nargs="?", default=DEFAULT_PREFIX_ID)
    prefix_attach.add_argument("--wrapper", default=None, help="Path to the Sikarugir wrapper app.")
    prefix_subparsers.add_parser("list", help="List recorded prefixes.")
    prefix_status = prefix_subparsers.add_parser("status", help="Show prefix readiness.")
    prefix_status.add_argument("prefix_id", nargs="?", default=DEFAULT_PREFIX_ID)

    plan = subparsers.add_parser("plan", help="Show a launch strategy for a profile.")
    plan.add_argument("profile_id", help="Profile id, for example repentance.")

    launch = subparsers.add_parser("launch", help="Plan or launch a Steam game.")
    launch_subparsers = launch.add_subparsers(dest="launch_command", required=True)
    dry_run = launch_subparsers.add_parser("dry-run", help="Build a launch command without running it.")
    dry_run.add_argument("profile_id", help="Profile id, for example repentance.")
    dry_run.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    run_launch = launch_subparsers.add_parser("run", help="Launch a Steam game and write logs.")
    run_launch.add_argument("profile_id", help="Profile id, for example repentance.")
    run_launch.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    summary = launch_subparsers.add_parser("summary", help="Show the latest launch summary.")
    summary.add_argument("profile_id", help="Profile id, for example repentance.")
    stop = launch_subparsers.add_parser("stop", help="Stop Wine and Steam processes for a prefix.")
    stop.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to stop.")

    diagnose = subparsers.add_parser("diagnose", help="Launch briefly and report which graphics layer loaded.")
    diagnose.add_argument("profile_id", help="Profile id, for example meccha-chameleon.")
    diagnose.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    diagnose.add_argument("--seconds", type=float, default=45, help="How long to let the game run (default 45).")
    diagnose.add_argument("--log", help="Analyze an existing log instead of launching. Must contain +loaddll lines.")

    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)

    if args.command == "list":
        print_profiles()
    elif args.command == "profile":
        print_profile(args.profile_id)
    elif args.command == "doctor":
        print_doctor(args.json)
    elif args.command == "steam-paths":
        print_steam_paths()
    elif args.command == "steam" and args.steam_command == "bootstrap-plan":
        print_steam_bootstrap_plan(args.prefix)
    elif args.command == "steam" and args.steam_command == "apps":
        print_steam_apps(args.prefix_id)
    elif args.command == "tooling":
        print_tooling()
    elif args.command == "checkpoints":
        print_checkpoints()
    elif args.command == "state":
        print_state()
    elif args.command == "fixes" and args.fixes_command == "plan":
        print_fixes_plan(args.profile_id, args.prefix)
    elif args.command == "fixes" and args.fixes_command == "apply":
        try:
            print_fixes_apply(args.profile_id, args.prefix, args.fix_id)
        except ValueError as error:
            raise SystemExit(str(error)) from error
    elif args.command == "fixes" and args.fixes_command == "undo":
        try:
            print_fixes_undo(args.profile_id, args.prefix, args.fix_id)
        except ValueError as error:
            raise SystemExit(str(error)) from error
    elif args.command == "prefix" and args.prefix_command == "create":
        print_prefix_create(args.prefix_id, args.runner)
    elif args.command == "prefix" and args.prefix_command == "attach-sikarugir":
        print_prefix_attach_sikarugir(args.prefix_id, args.wrapper)
    elif args.command == "prefix" and args.prefix_command == "list":
        print_prefix_list()
    elif args.command == "prefix" and args.prefix_command == "status":
        print_prefix_status(args.prefix_id)
    elif args.command == "plan":
        print_plan(args.profile_id)
    elif args.command == "launch" and args.launch_command == "dry-run":
        print_launch_dry_run(args.profile_id, args.prefix)
    elif args.command == "launch" and args.launch_command == "run":
        print_launch(args.profile_id, args.prefix)
    elif args.command == "launch" and args.launch_command == "summary":
        print_launch_summary(args.profile_id)
    elif args.command == "launch" and args.launch_command == "stop":
        print_launch_stop(args.prefix)
    elif args.command == "diagnose":
        print_diagnose(args.profile_id, args.prefix, args.seconds, args.log)
    else:
        raise SystemExit(f"Unhandled command: {args.command}")

    return 0
