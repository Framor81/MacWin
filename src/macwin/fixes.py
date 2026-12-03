"""Apply and undo the fixes a profile declares.

A profile lists its fixes as data (see docs/profile-schema.md). Two types exist:

- ini-set: set `key=value` in a settings file after backing it up.
- copy-files: copy named files into a folder and record a manifest, so undo
  removes only what was copied.
"""

from __future__ import annotations

import json
import shutil
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from .config import AppPaths
from .prefixes import DEFAULT_PREFIX_ID, get_prefix_status, prefix_path, read_prefix_record
from .profiles import GameProfile
from .steam import get_app_status


@dataclass(frozen=True)
class FixAction:
    id: str
    title: str
    description: str
    kind: str
    experimental: bool
    target: Path
    backup: Path
    available: bool
    applied: bool
    reason: str = ""
    spec: dict[str, Any] = field(default_factory=dict)
    source: Path | None = None


def game_install_dir(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
) -> Path | None:
    prefix = get_prefix_status(prefix_id, paths)
    app_id = profile.steam_app_ids.get("base_game") or profile.steam_app_ids.get("game")
    if app_id is None:
        return None

    status = get_app_status(prefix.path, app_id)
    if status.manifest is None or not status.manifest.install_dir:
        return None

    return status.manifest.path.parent / "common" / status.manifest.install_dir


def placeholder_values(profile: GameProfile, prefix_id: str, paths: AppPaths | None) -> dict[str, Path | None]:
    prefix = get_prefix_status(prefix_id, paths).path
    record = read_prefix_record(prefix_path(prefix_id, paths))
    return {
        "prefix": prefix,
        "wrapper": record.wrapper_path if record is not None else None,
        "game": game_install_dir(profile, prefix_id, paths),
    }


def resolve_path(template: str, values: dict[str, Path | None]) -> tuple[Path | None, str]:
    """Fill in placeholders. Returns the path, or None and the reason it can't be found."""
    if template.startswith("{documents}/"):
        prefix = values["prefix"]
        rest = template.removeprefix("{documents}/")
        # Wine users often symlink to one Documents folder, so compare real paths.
        matches = {match.resolve() for match in prefix.glob(f"drive_c/users/*/Documents/{rest}") if match.exists()}
        if len(matches) == 1:
            return matches.pop(), ""
        if matches:
            return None, f"{rest} exists under several Wine users; edit the intended file manually."
        return None, f"{rest} not found. Run the game once to create it."

    for name, value in values.items():
        token = "{" + name + "}"
        if token in template:
            if value is None:
                return None, f"The {name} folder was not found."
            template = template.replace(token, str(value))
    return Path(template), ""


def plan_fix(spec: dict[str, Any], values: dict[str, Path | None]) -> FixAction:
    base = {
        "id": spec["id"],
        "title": spec["title"],
        "description": spec.get("description", ""),
        "kind": spec["type"],
        "experimental": bool(spec.get("experimental", False)),
        "spec": spec,
    }
    if spec["type"] == "ini-set":
        target, reason = resolve_path(spec["file"], values)
        if target is None:
            placeholder = Path(spec["file"])
            return FixAction(**base, target=placeholder, backup=placeholder, available=False, applied=False, reason=reason)
        line = f"{spec['key']}={spec['value']}"
        applied = target.exists() and line in target.read_text(encoding="utf-8", errors="replace").splitlines()
        backup = target.with_name(target.name + spec.get("backup_suffix", ".macwin-backup"))
        return FixAction(**base, target=target, backup=backup, available=target.exists(), applied=applied)

    source, source_reason = resolve_path(spec["from"], values)
    destination, destination_reason = resolve_path(spec["to"], values)
    if source is None or destination is None:
        placeholder = Path(spec["to"])
        reason = source_reason or destination_reason
        return FixAction(**base, target=placeholder, backup=placeholder, available=False, applied=False, reason=reason)

    manifest = destination / spec.get("manifest", f".macwin-{spec['id']}.json")
    missing = [name for name in spec["files"] if not (source / name).exists() and not (destination / name).exists()]
    reason = f"Missing files in {source}: {', '.join(missing)}" if missing else ""
    if not destination.is_dir():
        reason = f"{destination} does not exist."
    return FixAction(
        **base,
        target=manifest,
        backup=manifest,
        available=destination.is_dir() and not missing,
        applied=manifest.exists(),
        reason=reason,
        source=source,
    )


def plan_fixes(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
) -> list[FixAction]:
    if not profile.fixes:
        return []
    values = placeholder_values(profile, prefix_id, paths)
    return [plan_fix(spec, values) for spec in profile.fixes]


def apply_fix(fix: FixAction) -> str:
    if fix.applied:
        return f"{fix.id}: already applied"

    if fix.kind == "ini-set":
        if fix.backup.exists():
            return f"{fix.id}: backup already exists"
        key = fix.spec["key"]
        text = fix.target.read_text(encoding="utf-8", errors="replace")
        if not any(line.startswith(f"{key}=") for line in text.splitlines()):
            return f"{fix.id}: {key} setting missing"
        shutil.copy2(fix.target, fix.backup)
        updated = "\n".join(
            f"{key}={fix.spec['value']}" if line.startswith(f"{key}=") else line for line in text.splitlines()
        )
        fix.target.write_text(updated + ("\n" if text.endswith("\n") else ""), encoding="utf-8")
        return f"{fix.id}: applied"

    destination = fix.target.parent
    copied: list[str] = []
    skipped: list[str] = []
    for name in fix.spec["files"]:
        if (destination / name).exists():
            skipped.append(name)
            continue
        shutil.copy2(fix.source / name, destination / name)
        copied.append(name)
    fix.target.write_text(
        json.dumps({"fix_id": fix.id, "copied": copied, "skipped_existing": skipped}, indent=2),
        encoding="utf-8",
    )
    return f"{fix.id}: applied ({len(copied)} copied, {len(skipped)} already present)"


def undo_fix(fix: FixAction) -> str:
    if fix.kind == "ini-set":
        if not fix.backup.exists():
            return f"{fix.id}: backup missing"
        shutil.copy2(fix.backup, fix.target)
        fix.backup.unlink()
        return f"{fix.id}: undone"

    if not fix.target.exists():
        return f"{fix.id}: manifest missing"
    data = json.loads(fix.target.read_text(encoding="utf-8"))
    removed = 0
    for name in data.get("copied", []):
        copied = fix.target.parent / name
        if copied.exists():
            copied.unlink()
            removed += 1
    fix.target.unlink()
    return f"{fix.id}: undone ({removed} removed)"


def format_fixes(fixes: list[FixAction]) -> str:
    if not fixes:
        return "No fixes available."

    lines = ["Available fixes", "==============="]
    for fix in fixes:
        lines.append("")
        lines.append(f"{fix.id}{' (experimental)' if fix.experimental else ''}")
        lines.append(f"Title: {fix.title}")
        lines.append(f"Available: {'yes' if fix.available else 'no'}")
        if fix.reason:
            lines.append(f"Reason: {fix.reason}")
        lines.append(f"Applied: {'yes' if fix.applied else 'no'}")
        lines.append(f"Target: {fix.target}")
        if fix.backup != fix.target:
            lines.append(f"Backup: {fix.backup}")
        lines.append(f"Description: {fix.description}")
    return "\n".join(lines)


def apply_fixes(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
    fix_id: str | None = None,
) -> str:
    fixes = select_fixes(plan_fixes(profile, prefix_id, paths), fix_id)
    results = [apply_fix(fix) for fix in fixes if fix.available]
    return "\n".join(results) if results else "No applicable fixes."


def undo_fixes(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
    fix_id: str | None = None,
) -> str:
    fixes = select_fixes(plan_fixes(profile, prefix_id, paths), fix_id, undo=True)
    results = [undo_fix(fix) for fix in fixes if fix.available or fix.applied]
    return "\n".join(results) if results else "No applicable fixes."


def select_fixes(fixes: list[FixAction], fix_id: str | None, undo: bool = False) -> list[FixAction]:
    if fix_id is not None:
        selected = [fix for fix in fixes if fix.id == fix_id]
        if not selected:
            raise ValueError(f"Unknown fix '{fix_id}'. Inspect available ids with `macwin fixes plan`.")
        return selected
    return [fix for fix in fixes if undo or not fix.experimental]
