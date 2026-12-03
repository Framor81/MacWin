from __future__ import annotations

import json
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path

from .config import AppPaths, default_app_paths


DEFAULT_PREFIX_ID = "steam-main"


@dataclass(frozen=True)
class PrefixStatus:
    id: str
    path: Path
    exists: bool
    steam_exe: Path | None

    @property
    def ready(self) -> bool:
        return self.exists and self.steam_exe is not None


@dataclass(frozen=True)
class PrefixRecord:
    id: str
    path: Path
    created_at: str
    runner_id: str | None
    purpose: str
    wrapper_path: Path | None = None
    wrapper_prefix_path: Path | None = None


def prefix_path(prefix_id: str = DEFAULT_PREFIX_ID, paths: AppPaths | None = None) -> Path:
    resolved = paths or default_app_paths()
    return resolved.prefixes / prefix_id


def metadata_path(prefix: Path) -> Path:
    return prefix / "macwin-prefix.json"


def validate_prefix_id(prefix_id: str) -> None:
    if not prefix_id:
        raise ValueError("Prefix id cannot be empty")
    allowed = set("abcdefghijklmnopqrstuvwxyz0123456789-")
    if any(char not in allowed for char in prefix_id):
        raise ValueError("Prefix id must use lowercase letters, numbers, and hyphens only")
    if prefix_id.startswith("-") or prefix_id.endswith("-") or "--" in prefix_id:
        raise ValueError("Prefix id cannot start, end, or repeat hyphens")


def steam_exe_candidates(prefix: Path) -> list[Path]:
    return [
        prefix / "drive_c/Program Files (x86)/Steam/steam.exe",
        prefix / "drive_c/Program Files/Steam/steam.exe",
    ]


def find_windows_steam(prefix: Path) -> Path | None:
    for candidate in steam_exe_candidates(prefix):
        if candidate.exists():
            return candidate
    return None


def sikarugir_prefix_path(wrapper_path: Path) -> Path:
    return wrapper_path / "Contents/SharedSupport/prefix"


def find_sikarugir_wrapper(name: str = "MacWin.app") -> Path | None:
    candidates = [
        Path.home() / "Applications/Sikarugir" / name,
        Path.home() / "Applications" / name,
        Path("/Applications") / name,
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate
    return None


def get_prefix_status(prefix_id: str = DEFAULT_PREFIX_ID, paths: AppPaths | None = None) -> PrefixStatus:
    path = prefix_path(prefix_id, paths)
    record = read_prefix_record(path)
    effective_path = record.wrapper_prefix_path if record and record.wrapper_prefix_path else path
    return PrefixStatus(
        id=prefix_id,
        path=effective_path,
        exists=effective_path.exists(),
        steam_exe=find_windows_steam(effective_path),
    )


def create_prefix(
    prefix_id: str = DEFAULT_PREFIX_ID,
    paths: AppPaths | None = None,
    runner_id: str | None = None,
) -> PrefixRecord:
    validate_prefix_id(prefix_id)
    path = prefix_path(prefix_id, paths)
    path.mkdir(parents=True, exist_ok=True)

    record = PrefixRecord(
        id=prefix_id,
        path=path,
        created_at=datetime.now(timezone.utc).replace(microsecond=0).isoformat(),
        runner_id=runner_id,
        purpose="windows-steam-prefix",
    )
    write_prefix_record(record)
    return record


def write_prefix_record(record: PrefixRecord) -> None:
    data = asdict(record)
    data["path"] = str(record.path)
    if record.wrapper_path is not None:
        data["wrapper_path"] = str(record.wrapper_path)
    if record.wrapper_prefix_path is not None:
        data["wrapper_prefix_path"] = str(record.wrapper_prefix_path)
    metadata_path(record.path).write_text(json.dumps(data, indent=2, sort_keys=True), encoding="utf-8")


def read_prefix_record(path: Path) -> PrefixRecord | None:
    metadata = metadata_path(path)
    if not metadata.exists():
        return None

    data = json.loads(metadata.read_text(encoding="utf-8"))
    return PrefixRecord(
        id=str(data["id"]),
        path=Path(data["path"]),
        created_at=str(data["created_at"]),
        runner_id=data.get("runner_id"),
        purpose=str(data.get("purpose", "windows-steam-prefix")),
        wrapper_path=Path(data["wrapper_path"]) if data.get("wrapper_path") else None,
        wrapper_prefix_path=Path(data["wrapper_prefix_path"]) if data.get("wrapper_prefix_path") else None,
    )


def attach_sikarugir_wrapper(
    prefix_id: str = DEFAULT_PREFIX_ID,
    wrapper_path: Path | None = None,
    paths: AppPaths | None = None,
) -> PrefixRecord:
    validate_prefix_id(prefix_id)
    path = prefix_path(prefix_id, paths)
    record = read_prefix_record(path)
    if record is None:
        record = create_prefix(prefix_id, paths, runner_id="sikarugir")

    resolved_wrapper = wrapper_path or find_sikarugir_wrapper()
    if resolved_wrapper is None or not resolved_wrapper.exists():
        raise FileNotFoundError("Sikarugir wrapper not found. Expected ~/Applications/Sikarugir/MacWin.app")

    updated = PrefixRecord(
        id=record.id,
        path=record.path,
        created_at=record.created_at,
        runner_id="sikarugir",
        purpose=record.purpose,
        wrapper_path=resolved_wrapper,
        wrapper_prefix_path=sikarugir_prefix_path(resolved_wrapper),
    )
    write_prefix_record(updated)
    return updated


def list_prefix_records(paths: AppPaths | None = None) -> list[PrefixRecord]:
    resolved = paths or default_app_paths()
    if not resolved.prefixes.exists():
        return []

    records: list[PrefixRecord] = []
    for child in sorted(resolved.prefixes.iterdir()):
        if not child.is_dir():
            continue
        record = read_prefix_record(child)
        if record is not None:
            records.append(record)
    return records


def format_prefix_record(record: PrefixRecord) -> str:
    return (
        f"Prefix created: {record.id}\n"
        f"Path: {record.path}\n"
        f"Metadata: {metadata_path(record.path)}\n"
        f"Runner: {record.runner_id or 'not selected'}\n"
        f"Wrapper: {record.wrapper_path if record.wrapper_path else 'not linked'}\n"
        f"Wrapper prefix: {record.wrapper_prefix_path if record.wrapper_prefix_path else 'not linked'}\n"
        f"Purpose: {record.purpose}"
    )


def format_prefix_list(records: list[PrefixRecord]) -> str:
    if not records:
        return "No prefixes recorded."

    lines = ["Recorded prefixes", "================="]
    for record in records:
        steam_exe = find_windows_steam(record.path)
        lines.append("")
        lines.append(f"{record.id}")
        lines.append(f"Path: {record.path}")
        lines.append(f"Created: {record.created_at}")
        lines.append(f"Runner: {record.runner_id or 'not selected'}")
        if record.wrapper_path is not None:
            lines.append(f"Wrapper: {record.wrapper_path}")
        effective_path = record.wrapper_prefix_path if record.wrapper_prefix_path else record.path
        steam_exe = find_windows_steam(effective_path)
        lines.append(f"Effective prefix: {effective_path}")
        lines.append(f"Windows Steam: {'found' if steam_exe else 'missing'}")
        lines.append(f"Ready: {'yes' if effective_path.exists() and steam_exe else 'no'}")
    return "\n".join(lines)


def format_prefix_status(status: PrefixStatus) -> str:
    lines = [
        f"Prefix: {status.id}",
        "=" * (len(status.id) + 8),
        f"Path: {status.path}",
        f"Exists: {'yes' if status.exists else 'no'}",
        f"Windows Steam: {status.steam_exe if status.steam_exe else 'missing'}",
        f"Ready: {'yes' if status.ready else 'no'}",
    ]
    return "\n".join(lines)
