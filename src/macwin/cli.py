from __future__ import annotations

import argparse
import json
from pathlib import Path

from . import __version__
from .commands import (
    build_dry_run,
    format_dry_run,
    format_launch_result,
    format_stop_result,
    launch_profile,
    profile_renderer,
    stop_prefix,
)
from .diagnose import analyze_log, format_diagnosis, run_diagnose
from .doctor import collect_diagnostics, diagnostics_to_json, format_diagnostics
from .fixes import apply_fixes, format_fixes, plan_fixes, undo_fixes
from .logs import latest_summary_path, read_launch_summary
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
from .setup import run_setup
from .steam import format_profile_steam_statuses, get_profile_steam_statuses


def cmd_list(args: argparse.Namespace) -> None:
    for profile in load_profiles():
        app_ids = ", ".join(f"{key}: {value}" for key, value in profile.steam_app_ids.items())
        print(f"{profile.id}: {profile.name} ({app_ids})")


def cmd_profile(args: argparse.Namespace) -> None:
    print(find_profile(args.profile_id).to_json())


def cmd_doctor(args: argparse.Namespace) -> None:
    diagnostics = collect_diagnostics()
    print(diagnostics_to_json(diagnostics) if args.json else format_diagnostics(diagnostics))


def cmd_steam_apps(args: argparse.Namespace) -> None:
    print(format_profile_steam_statuses(args.prefix_id, get_profile_steam_statuses(args.prefix_id)))


def cmd_prefix_create(args: argparse.Namespace) -> None:
    print(format_prefix_record(create_prefix(args.prefix_id, runner_id=args.runner)))


def cmd_prefix_attach(args: argparse.Namespace) -> None:
    wrapper = Path(args.wrapper).expanduser() if args.wrapper else None
    print(format_prefix_record(attach_sikarugir_wrapper(args.prefix_id, wrapper)))


def cmd_prefix_list(args: argparse.Namespace) -> None:
    print(format_prefix_list(list_prefix_records()))


def cmd_prefix_status(args: argparse.Namespace) -> None:
    print(format_prefix_status(get_prefix_status(args.prefix_id)))


def cmd_launch_dry_run(args: argparse.Namespace) -> None:
    print(format_dry_run(build_dry_run(find_profile(args.profile_id), args.prefix)))


def cmd_launch_run(args: argparse.Namespace) -> None:
    print(format_launch_result(launch_profile(find_profile(args.profile_id), args.prefix)))


def cmd_launch_summary(args: argparse.Namespace) -> None:
    summary = read_launch_summary(args.profile_id)
    if summary is None:
        print(f"No launch summary found at {latest_summary_path(args.profile_id)}")
        return
    print(json.dumps(summary, indent=2, sort_keys=True))


def cmd_launch_stop(args: argparse.Namespace) -> None:
    print(format_stop_result(stop_prefix(args.prefix)))


def cmd_diagnose(args: argparse.Namespace) -> None:
    profile = find_profile(args.profile_id)
    if args.log is not None:
        log = Path(args.log).expanduser()
        diagnosis = analyze_log(log.read_text(encoding="utf-8", errors="replace"), profile_renderer(profile))
    else:
        diagnosis, log = run_diagnose(profile, args.prefix, args.seconds)
    print(format_diagnosis(profile.name, diagnosis, log))


def cmd_fixes_plan(args: argparse.Namespace) -> None:
    print(format_fixes(plan_fixes(find_profile(args.profile_id), args.prefix)))


def cmd_fixes_apply(args: argparse.Namespace) -> None:
    print(apply_fixes(find_profile(args.profile_id), args.prefix, fix_id=args.fix_id))


def cmd_fixes_undo(args: argparse.Namespace) -> None:
    print(undo_fixes(find_profile(args.profile_id), args.prefix, fix_id=args.fix_id))


def cmd_setup(args: argparse.Namespace) -> None:
    print(run_setup(args.name, args.prefix))


def add_command(subparsers, name: str, handler, help_text: str, *, game: bool = False, prefix: bool = False):
    parser = subparsers.add_parser(name, help=help_text)
    parser.set_defaults(handler=handler)
    if game:
        parser.add_argument("profile_id", help="Game id from `macwin list`, for example repentance.")
    if prefix:
        parser.add_argument("--prefix", default=DEFAULT_PREFIX_ID, help="Prefix id to use.")
    return parser


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="macwin")
    parser.add_argument("--version", action="version", version=f"MacWin {__version__}")
    commands = parser.add_subparsers(dest="command", required=True)

    setup = add_command(
        commands, "setup", cmd_setup, "Create a Sikarugir wrapper with Windows Steam and sign in.", prefix=True
    )
    setup.add_argument("--name", default="MacWin Steam", help='Wrapper name (default "MacWin Steam").')
    add_command(commands, "list", cmd_list, "List supported games.")
    add_command(commands, "doctor", cmd_doctor, "Check this Mac's prerequisites.").add_argument(
        "--json", action="store_true", help="Print machine-readable JSON."
    )

    launch = commands.add_parser("launch", help="Launch, preview or stop a game.").add_subparsers(
        dest="launch_command", required=True
    )
    add_command(launch, "run", cmd_launch_run, "Launch a game and write logs.", game=True, prefix=True)
    add_command(launch, "dry-run", cmd_launch_dry_run, "Show the launch command without running it.", game=True, prefix=True)
    add_command(launch, "summary", cmd_launch_summary, "Show the latest launch summary.", game=True)
    add_command(launch, "stop", cmd_launch_stop, "Stop Wine, Steam and every game in the prefix.", prefix=True)

    diagnose = add_command(
        commands, "diagnose", cmd_diagnose, "Launch briefly and report which graphics layer loaded.", game=True, prefix=True
    )
    diagnose.add_argument("--seconds", type=float, default=45, help="How long to let the game run (default 45).")
    diagnose.add_argument("--log", help="Analyze an existing log instead of launching. Must contain +loaddll lines.")

    fixes = commands.add_parser("fixes", help="Plan, apply or undo a game's fixes.").add_subparsers(
        dest="fixes_command", required=True
    )
    add_command(fixes, "plan", cmd_fixes_plan, "Show a game's fixes.", game=True, prefix=True)
    add_command(fixes, "apply", cmd_fixes_apply, "Apply fixes after backing up.", game=True, prefix=True).add_argument(
        "--fix-id", help="Apply only this fix; required for experimental fixes."
    )
    add_command(fixes, "undo", cmd_fixes_undo, "Undo fixes from their backups.", game=True, prefix=True).add_argument(
        "--fix-id", help="Undo only this fix."
    )

    prefix = commands.add_parser("prefix", help="Attach or inspect a Wine prefix.").add_subparsers(
        dest="prefix_command", required=True
    )
    attach = add_command(prefix, "attach-sikarugir", cmd_prefix_attach, "Attach a Sikarugir wrapper.")
    attach.add_argument("prefix_id", nargs="?", default=DEFAULT_PREFIX_ID)
    attach.add_argument("--wrapper", default=None, help="Path to the Sikarugir wrapper app.")
    add_command(prefix, "status", cmd_prefix_status, "Show prefix readiness.").add_argument(
        "prefix_id", nargs="?", default=DEFAULT_PREFIX_ID
    )
    add_command(prefix, "list", cmd_prefix_list, "List recorded prefixes.")
    create = add_command(prefix, "create", cmd_prefix_create, "Create a local prefix record.")
    create.add_argument("prefix_id", nargs="?", default=DEFAULT_PREFIX_ID)
    create.add_argument("--runner", default=None, help="Optional runner id for this prefix.")

    steam = commands.add_parser("steam", help="Inspect Windows Steam in a prefix.").add_subparsers(
        dest="steam_command", required=True
    )
    add_command(steam, "apps", cmd_steam_apps, "Show which supported games are installed.").add_argument(
        "prefix_id", nargs="?", default=DEFAULT_PREFIX_ID
    )

    add_command(commands, "profile", cmd_profile, "Print a game's profile as JSON.", game=True)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        args.handler(args)
    except ValueError as error:
        raise SystemExit(str(error)) from error
    return 0
