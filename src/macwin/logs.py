from __future__ import annotations

import json
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from .config import AppPaths, default_app_paths


@dataclass(frozen=True)
class LaunchSummary:
    profile_id: str
    prefix_id: str
    runner: str
    app_id: int
    command: list[str]
    cwd: str
    log_path: str
    started_at: str
    process_id: int | None
    status: str
    blockers: list[str]


def utc_timestamp() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def launch_log_dir(profile_id: str, paths: AppPaths | None = None) -> Path:
    resolved = paths or default_app_paths()
    return resolved.logs / profile_id


def latest_log_path(profile_id: str, paths: AppPaths | None = None) -> Path:
    return launch_log_dir(profile_id, paths) / "latest.log"


def latest_summary_path(profile_id: str, paths: AppPaths | None = None) -> Path:
    return launch_log_dir(profile_id, paths) / "latest.json"


def write_launch_summary(summary: LaunchSummary, paths: AppPaths | None = None) -> Path:
    summary_path = latest_summary_path(summary.profile_id, paths)
    summary_path.parent.mkdir(parents=True, exist_ok=True)
    summary_path.write_text(json.dumps(asdict(summary), indent=2, sort_keys=True), encoding="utf-8")
    return summary_path


def read_launch_summary(profile_id: str, paths: AppPaths | None = None) -> dict[str, Any] | None:
    summary_path = latest_summary_path(profile_id, paths)
    if not summary_path.exists():
        return None
    return json.loads(summary_path.read_text(encoding="utf-8"))
