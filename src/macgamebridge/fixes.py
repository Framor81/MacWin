from __future__ import annotations

import json
import shutil
from dataclasses import dataclass, field
from pathlib import Path

from .config import AppPaths
from .prefixes import DEFAULT_PREFIX_ID, get_prefix_status, prefix_path, read_prefix_record
from .profiles import GameProfile
from .steam import get_app_status


VCRUN2022_X64_DLLS = [
    "concrt140.dll",
    "msvcp140.dll",
    "msvcp140_1.dll",
    "msvcp140_2.dll",
    "msvcp140_atomic_wait.dll",
    "msvcp140_codecvt_ids.dll",
    "vcruntime140.dll",
    "vcruntime140_1.dll",
    "vcruntime140_threads.dll",
]

MECCHA_DXMT_DLLS = [
    "d3d10core.dll",
    "d3d11.dll",
    "dxgi.dll",
    "nvapi64.dll",
    "nvngx.dll",
    "winemetal.dll",
]


@dataclass(frozen=True)
class FixAction:
    id: str
    title: str
    description: str
    target: Path
    backup: Path
    available: bool
    applied: bool
    details: dict[str, str] = field(default_factory=dict)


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


def isaac_install_dir(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
) -> Path | None:
    return game_install_dir(profile, prefix_id, paths)


def meccha_vcrun_fix(profile: GameProfile, prefix_id: str, paths: AppPaths | None) -> FixAction | None:
    install_dir = game_install_dir(profile, prefix_id, paths)
    if install_dir is None:
        return None

    prefix = get_prefix_status(prefix_id, paths)
    source_dir = prefix.path / "drive_c/windows/system32"
    missing_sources = [
        dll
        for dll in VCRUN2022_X64_DLLS
        if not (source_dir / dll).exists() and not (install_dir / dll).exists()
    ]
    manifest = install_dir / ".macwin-vcrun2022-x64.json"

    return FixAction(
        id="meccha-app-local-vcrun2022-x64",
        title="Copy VC++ 2015-2022 x64 runtime next to MECCHA",
        description=(
            "Copies the x64 VC++ runtime DLLs from the prefix into MECCHA's install folder. "
            "Some Unreal games check app-local runtime files even when the redistributable is installed."
        ),
        target=manifest,
        backup=manifest,
        available=not missing_sources,
        applied=manifest.exists(),
        details={
            "install_dir": str(install_dir),
            "source_dir": str(source_dir),
            "missing_sources": ", ".join(missing_sources),
        },
    )


def meccha_shipping_dir(profile: GameProfile, prefix_id: str, paths: AppPaths | None) -> Path | None:
    install_dir = game_install_dir(profile, prefix_id, paths)
    if install_dir is None:
        return None
    return install_dir / "Chameleon/Binaries/Win64"


def meccha_dxmt_renderer_fix(profile: GameProfile, prefix_id: str, paths: AppPaths | None) -> FixAction | None:
    shipping_dir = meccha_shipping_dir(profile, prefix_id, paths)
    if shipping_dir is None:
        return None

    resolved_paths = paths
    prefix = get_prefix_status(prefix_id, resolved_paths)
    record = read_prefix_record(prefix_path(prefix_id, resolved_paths))
    wrapper = record.wrapper_path if record is not None else None
    source_dir = None
    if wrapper is not None:
        source_dir = wrapper / "Contents/Frameworks/renderer/dxmt/wine/x86_64-windows"

    missing_sources = [
        dll
        for dll in MECCHA_DXMT_DLLS
        if source_dir is None or not (source_dir / dll).exists()
    ]
    manifest = shipping_dir / ".macwin-dxmt-renderer.json"

    return FixAction(
        id="meccha-app-local-dxmt-renderer",
        title="Copy DXMT renderer next to MECCHA shipping exe",
        description=(
            "Copies Sikarugir's DXMT D3D11 renderer DLLs next to the Unreal shipping executable. "
            "This is for the D3D11 Feature Level 11.0 error on Apple Silicon."
        ),
        target=manifest,
        backup=manifest,
        available=shipping_dir.exists() and not missing_sources,
        applied=manifest.exists(),
        details={
            "prefix": str(prefix.path),
            "experimental": "true",
            "shipping_dir": str(shipping_dir),
            "source_dir": str(source_dir) if source_dir is not None else "",
            "missing_sources": ", ".join(missing_sources),
        },
    )


def isaac_options_path(prefix_id: str, paths: AppPaths | None) -> Path | None:
    prefix = get_prefix_status(prefix_id, paths)
    users = prefix.path / "drive_c/users"
    candidates = {
        candidate.resolve()
        for candidate in users.glob("*/Documents/My Games/Binding of Isaac Repentance/options.ini")
        if candidate.is_file()
    }
    return next(iter(candidates)) if len(candidates) == 1 else None


def isaac_disable_mods_fix(prefix_id: str, paths: AppPaths | None) -> FixAction:
    options = isaac_options_path(prefix_id, paths)
    if options is None:
        users = get_prefix_status(prefix_id, paths).path / "drive_c/users"
        return FixAction(
            id="isaac-disable-mods",
            title="Disable Isaac mods for a clean launch test",
            description=(
                "No unique Repentance options.ini found under Wine users. "
                "Run Isaac once to create it. If several Wine users have settings, "
                "edit the intended options.ini manually. No files were selected."
            ),
            target=users,
            backup=users,
            available=False,
            applied=False,
        )
    backup = options.with_name("options.ini.macwin-mods-backup")
    applied = False
    if options.exists():
        applied = "EnableMods=0" in options.read_text(encoding="utf-8", errors="replace")

    return FixAction(
        id="isaac-disable-mods",
        title="Disable Isaac mods for a clean launch test",
        description=(
            "Sets EnableMods=0 in Isaac's options.ini after saving a backup. "
            "Use this optional troubleshooting step when mods prevent a clean launch."
        ),
        target=options,
        backup=backup,
        available=options.exists(),
        applied=applied,
    )


def plan_fixes(
    profile: GameProfile,
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
) -> list[FixAction]:
    if profile.id == "meccha-chameleon":
        fixes = [
            fix
            for fix in (
                meccha_vcrun_fix(profile, prefix_id, paths),
                meccha_dxmt_renderer_fix(profile, prefix_id, paths),
            )
            if fix is not None
        ]
        return fixes

    if profile.id != "repentance":
        return []

    install_dir = isaac_install_dir(profile, prefix_id, paths)
    fixes = [isaac_disable_mods_fix(prefix_id, paths)]
    if install_dir is None:
        return fixes

    openal = install_dir / "OpenAL32.dll"
    disabled = install_dir / "OpenAL32.dll.macwin-disabled"
    if disabled.exists() and not openal.exists():
        fixes.append(
            FixAction(
                id="isaac-disable-bundled-openal",
                title="Disable bundled OpenAL32.dll",
                description=(
                    "Renames Isaac's bundled OpenAL32.dll so Wine can use its own OpenAL path. "
                    "This fix is kept only so an already-applied change can be undone."
                ),
                target=openal,
                backup=disabled,
                available=openal.exists() or disabled.exists(),
                applied=disabled.exists() and not openal.exists(),
            )
        )
    return fixes


def apply_meccha_vcrun_fix(fix: FixAction) -> str:
    if fix.applied:
        return f"{fix.id}: already applied"
    if not fix.available:
        missing = fix.details.get("missing_sources") or "unknown"
        return f"{fix.id}: missing runtime DLLs: {missing}"

    install_dir = Path(fix.details["install_dir"])
    source_dir = Path(fix.details["source_dir"])
    copied: list[str] = []
    skipped: list[str] = []

    for dll in VCRUN2022_X64_DLLS:
        destination = install_dir / dll
        if destination.exists():
            skipped.append(dll)
            continue
        shutil.copy2(source_dir / dll, destination)
        copied.append(dll)

    fix.target.write_text(
        json.dumps({"fix_id": fix.id, "copied": copied, "skipped_existing": skipped}, indent=2),
        encoding="utf-8",
    )
    return f"{fix.id}: applied ({len(copied)} copied, {len(skipped)} already present)"


def apply_meccha_dxmt_renderer_fix(fix: FixAction) -> str:
    if fix.applied:
        return f"{fix.id}: already applied"
    if not fix.available:
        missing = fix.details.get("missing_sources") or "unknown"
        return f"{fix.id}: missing renderer DLLs: {missing}"

    shipping_dir = Path(fix.details["shipping_dir"])
    source_dir = Path(fix.details["source_dir"])
    copied: list[str] = []
    skipped: list[str] = []

    for dll in MECCHA_DXMT_DLLS:
        destination = shipping_dir / dll
        if destination.exists():
            skipped.append(dll)
            continue
        shutil.copy2(source_dir / dll, destination)
        copied.append(dll)

    fix.target.write_text(
        json.dumps({"fix_id": fix.id, "copied": copied, "skipped_existing": skipped}, indent=2),
        encoding="utf-8",
    )
    return f"{fix.id}: applied ({len(copied)} copied, {len(skipped)} already present)"


def apply_isaac_disable_mods_fix(fix: FixAction) -> str:
    if fix.applied:
        return f"{fix.id}: already applied"
    if not fix.target.exists():
        return f"{fix.id}: options.ini missing"
    if fix.backup.exists():
        return f"{fix.id}: backup already exists"

    text = fix.target.read_text(encoding="utf-8", errors="replace")
    if "EnableMods=" not in text:
        return f"{fix.id}: EnableMods setting missing"

    shutil.copy2(fix.target, fix.backup)
    updated = "\n".join(
        "EnableMods=0" if line.startswith("EnableMods=") else line
        for line in text.splitlines()
    )
    if text.endswith("\n"):
        updated += "\n"
    fix.target.write_text(updated, encoding="utf-8")
    return f"{fix.id}: applied"


def apply_fix(fix: FixAction) -> str:
    if fix.id == "meccha-app-local-vcrun2022-x64":
        return apply_meccha_vcrun_fix(fix)
    if fix.id == "meccha-app-local-dxmt-renderer":
        return apply_meccha_dxmt_renderer_fix(fix)
    if fix.id == "isaac-disable-mods":
        return apply_isaac_disable_mods_fix(fix)

    if fix.applied:
        return f"{fix.id}: already applied"
    if not fix.target.exists():
        return f"{fix.id}: target missing"
    if fix.backup.exists():
        return f"{fix.id}: backup already exists"

    fix.target.rename(fix.backup)
    return f"{fix.id}: applied"


def undo_meccha_vcrun_fix(fix: FixAction) -> str:
    if not fix.target.exists():
        return f"{fix.id}: manifest missing"

    data = json.loads(fix.target.read_text(encoding="utf-8"))
    install_dir = Path(fix.details["install_dir"])
    removed: list[str] = []
    for dll in data.get("copied", []):
        destination = install_dir / dll
        if destination.exists():
            destination.unlink()
            removed.append(dll)

    fix.target.unlink()
    return f"{fix.id}: undone ({len(removed)} removed)"


def undo_meccha_dxmt_renderer_fix(fix: FixAction) -> str:
    if not fix.target.exists():
        return f"{fix.id}: manifest missing"

    data = json.loads(fix.target.read_text(encoding="utf-8"))
    shipping_dir = Path(fix.details["shipping_dir"])
    removed: list[str] = []
    for dll in data.get("copied", []):
        destination = shipping_dir / dll
        if destination.exists():
            destination.unlink()
            removed.append(dll)

    fix.target.unlink()
    return f"{fix.id}: undone ({len(removed)} removed)"


def undo_isaac_disable_mods_fix(fix: FixAction) -> str:
    if not fix.backup.exists():
        return f"{fix.id}: backup missing"

    shutil.copy2(fix.backup, fix.target)
    fix.backup.unlink()
    return f"{fix.id}: undone"


def undo_fix(fix: FixAction) -> str:
    if fix.id == "meccha-app-local-vcrun2022-x64":
        return undo_meccha_vcrun_fix(fix)
    if fix.id == "meccha-app-local-dxmt-renderer":
        return undo_meccha_dxmt_renderer_fix(fix)
    if fix.id == "isaac-disable-mods":
        return undo_isaac_disable_mods_fix(fix)

    if fix.target.exists():
        return f"{fix.id}: target already restored"
    if not fix.backup.exists():
        return f"{fix.id}: backup missing"

    fix.backup.rename(fix.target)
    return f"{fix.id}: undone"


def format_fixes(fixes: list[FixAction]) -> str:
    if not fixes:
        return "No fixes available."

    lines = ["Available fixes", "==============="]
    for fix in fixes:
        lines.append("")
        lines.append(f"{fix.id}")
        lines.append(f"Title: {fix.title}")
        lines.append(f"Available: {'yes' if fix.available else 'no'}")
        lines.append(f"Applied: {'yes' if fix.applied else 'no'}")
        lines.append(f"Target: {fix.target}")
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
    return [fix for fix in fixes if undo or fix.details.get("experimental") != "true"]
