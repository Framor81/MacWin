from __future__ import annotations

import json
import re
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from .paths import profile_dir

FIX_FIELDS = {"ini-set": ("file", "key", "value"), "copy-files": ("from", "to", "files")}
FIX_PATH_FIELDS = ("file", "from", "to")
PLACEHOLDERS = {"{game}", "{prefix}", "{wrapper}", "{documents}"}


@dataclass(frozen=True)
class GameProfile:
    id: str
    name: str
    steam_app_ids: dict[str, int]
    native_macos: bool
    listed_windows_requirement: str
    preferred_backend: str
    graphics: list[str]
    risk_notes: list[str]
    status: dict[str, Any] | None = None
    launch: dict[str, Any] | None = None
    fixes: list[dict[str, Any]] = field(default_factory=list)

    def to_json(self) -> str:
        return json.dumps(asdict(self), indent=2, sort_keys=True)


def load_profile_file(path: Path) -> GameProfile:
    data = json.loads(path.read_text(encoding="utf-8"))
    validate_profile_data(data, path)

    return GameProfile(
        id=data["id"],
        name=data["name"],
        steam_app_ids=dict(data["steam_app_ids"]),
        native_macos=bool(data["platform_status"]["native_macos"]),
        listed_windows_requirement=data["platform_status"]["listed_windows_requirement"],
        preferred_backend=data["compatibility"]["preferred_backend"],
        graphics=list(data["compatibility"]["graphics"]),
        risk_notes=list(data.get("risk_notes", [])),
        status=data.get("status"),
        launch=data.get("launch"),
        fixes=list(data.get("fixes", [])),
    )


def load_profiles() -> list[GameProfile]:
    directory = profile_dir()
    if not directory.exists():
        return []

    return [load_profile_file(path) for path in sorted(directory.glob("*.json"))]


def find_profile(profile_id: str) -> GameProfile:
    profiles = load_profiles()
    for profile in profiles:
        if profile.id == profile_id:
            return profile

    valid = ", ".join(profile.id for profile in profiles) or "none"
    raise SystemExit(f"Unknown profile '{profile_id}'. Valid profiles: {valid}")


def validate_profile_data(data: dict[str, Any], path: Path) -> None:
    required = ["id", "name", "steam_app_ids", "platform_status", "compatibility"]
    for key in required:
        if key not in data:
            raise ValueError(f"{path}: missing required key '{key}'")

    if not isinstance(data["steam_app_ids"], dict) or not data["steam_app_ids"]:
        raise ValueError(f"{path}: steam_app_ids must be a non-empty object")

    for key, value in data["steam_app_ids"].items():
        if not isinstance(key, str) or not isinstance(value, int):
            raise ValueError(f"{path}: steam_app_ids must map strings to integers")

    platform_status = data["platform_status"]
    if "native_macos" not in platform_status:
        raise ValueError(f"{path}: platform_status.native_macos is required")
    if "listed_windows_requirement" not in platform_status:
        raise ValueError(f"{path}: platform_status.listed_windows_requirement is required")

    compatibility = data["compatibility"]
    if "preferred_backend" not in compatibility:
        raise ValueError(f"{path}: compatibility.preferred_backend is required")
    if "graphics" not in compatibility or not isinstance(compatibility["graphics"], list):
        raise ValueError(f"{path}: compatibility.graphics must be a list")

    launch = data.get("launch")
    if launch is not None and not isinstance(launch, dict):
        raise ValueError(f"{path}: launch must be an object when present")
    if launch is not None and not isinstance(launch.get("env", {}), dict):
        raise ValueError(f"{path}: launch.env must be an object")

    for fix in data.get("fixes", []):
        validate_fix(fix, path)


def validate_fix(fix: dict[str, Any], path: Path) -> None:
    for key in ("id", "title", "type"):
        if not isinstance(fix.get(key), str) or not fix[key]:
            raise ValueError(f"{path}: every fix needs a string '{key}'")
    name = f"{path}: fix '{fix['id']}'"
    if fix["type"] not in FIX_FIELDS:
        raise ValueError(f"{name}: unknown type '{fix['type']}'. Use one of: {', '.join(FIX_FIELDS)}")
    for key in FIX_FIELDS[fix["type"]]:
        if key not in fix:
            raise ValueError(f"{name}: '{fix['type']}' needs '{key}'")
    if fix["type"] == "copy-files" and not (isinstance(fix["files"], list) and fix["files"]):
        raise ValueError(f"{name}: 'files' must be a non-empty list")
    for key in FIX_PATH_FIELDS:
        value = fix.get(key)
        if value is None:
            continue
        unknown = set(re.findall(r"\{[^}]*\}", value)) - PLACEHOLDERS
        if unknown:
            raise ValueError(f"{name}: unknown placeholder {', '.join(sorted(unknown))}")
        if "{documents}" in value and not value.startswith("{documents}/"):
            raise ValueError(f"{name}: {{documents}} must start the path")
