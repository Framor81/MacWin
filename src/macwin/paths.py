from __future__ import annotations

import os
from pathlib import Path


DEFAULT_PROFILE_DIR = Path(__file__).resolve().parent / "data/profiles"
PROFILE_DIR_ENV = "MACWIN_PROFILE_DIR"
LEGACY_PROFILE_DIR_ENV = "MACGAMEBRIDGE_PROFILE_DIR"  # Remove after 0.2.


def profile_dir() -> Path:
    configured = os.environ.get(PROFILE_DIR_ENV) or os.environ.get(LEGACY_PROFILE_DIR_ENV)
    if configured:
        return Path(configured).expanduser()
    return DEFAULT_PROFILE_DIR
