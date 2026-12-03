from __future__ import annotations

import json
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any


APP_NAME = "MacWin"


@dataclass(frozen=True)
class AppPaths:
    app_support: Path
    config_file: Path
    prefixes: Path
    logs: Path
    cache: Path


def default_app_paths(home: Path | None = None) -> AppPaths:
    base_home = home or Path.home()
    app_support = base_home / "Library/Application Support" / APP_NAME
    return AppPaths(
        app_support=app_support,
        config_file=app_support / "config.json",
        prefixes=app_support / "prefixes",
        logs=base_home / "Library/Logs" / APP_NAME,
        cache=base_home / "Library/Caches" / APP_NAME,
    )


def ensure_app_paths(paths: AppPaths | None = None) -> AppPaths:
    resolved = paths or default_app_paths()
    for path in [resolved.app_support, resolved.prefixes, resolved.logs, resolved.cache]:
        path.mkdir(parents=True, exist_ok=True)
    return resolved


def format_app_state(paths: AppPaths | None = None) -> str:
    resolved = paths or default_app_paths()
    lines = [
        "Local app state",
        "===============",
        f"App support: {resolved.app_support}",
        f"Config file: {resolved.config_file}",
        f"Prefixes: {resolved.prefixes}",
        f"Logs: {resolved.logs}",
        f"Cache: {resolved.cache}",
        "",
        "Stored data: non-secret local settings, prefix records, launch summaries, and log paths.",
        "Never stored: Steam credentials, Steam Guard codes, session tokens, payment data, or game files.",
    ]
    return "\n".join(lines)


def read_config(paths: AppPaths | None = None) -> dict[str, Any]:
    resolved = paths or default_app_paths()
    if not resolved.config_file.exists():
        return {}
    return json.loads(resolved.config_file.read_text(encoding="utf-8"))


def write_config(config: dict[str, Any], paths: AppPaths | None = None) -> None:
    resolved = ensure_app_paths(paths)
    reject_secret_keys(config)
    resolved.config_file.write_text(json.dumps(config, indent=2, sort_keys=True), encoding="utf-8")


def reject_secret_keys(data: dict[str, Any]) -> None:
    forbidden_fragments = ["password", "token", "cookie", "guard", "secret", "payment"]
    for key, value in data.items():
        normalized = key.lower()
        if any(fragment in normalized for fragment in forbidden_fragments):
            raise ValueError(f"Refusing to store secret-like key '{key}'")
        if isinstance(value, dict):
            reject_secret_keys(value)


def app_paths_as_dict(paths: AppPaths) -> dict[str, str]:
    return {key: str(value) for key, value in asdict(paths).items()}
