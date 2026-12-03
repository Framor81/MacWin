from __future__ import annotations

import os
import re
import subprocess
import time
from datetime import datetime
from pathlib import Path

# Only the connection state is read from Steam's log; account ids are ignored.
STATE_LINE = re.compile(r"^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\] \[([A-Za-z ]+),")
STEAM_ENV_KEYS = ("WINEPREFIX", "DYLD_FALLBACK_LIBRARY_PATH", "WINEESYNC", "WINEMSYNC")


def connection_log(prefix: Path) -> Path:
    return prefix / "drive_c/Program Files (x86)/Steam/logs/connection_log.txt"


def last_login_state(text: str, since: datetime | None = None) -> str | None:
    state = None
    for line in text.splitlines():
        match = STATE_LINE.match(line)
        if match is None:
            continue
        if since is not None and datetime.strptime(match[1], "%Y-%m-%d %H:%M:%S") < since:
            continue
        state = match[2]
    return state


def steam_running(prefix: Path) -> bool:
    """True if this prefix's steam.exe is running, not another wrapper's."""
    steam_dir = str(prefix / "drive_c/Program Files (x86)/Steam") + "/"
    result = subprocess.run(["ps", "-axo", "pid=,command="], capture_output=True, text=True, check=False)
    for line in result.stdout.splitlines():
        pid, _, command = line.strip().partition(" ")
        if steam_dir.lower() + "steam.exe" in command.lower():
            return True
        # After updating itself Steam restarts under its Windows path, which every
        # wrapper shares; the files it has open show which prefix it belongs to.
        if "\\steam\\steam.exe" in command.lower():
            files = subprocess.run(["lsof", "-Fn", "-p", pid], capture_output=True, text=True, check=False)
            if steam_dir in files.stdout:
                return True
    return False


def steam_signed_in(prefix: Path, since: datetime | None = None) -> bool:
    log = connection_log(prefix)
    if not steam_running(prefix) or not log.exists():
        return False
    text = log.read_text(encoding="utf-8", errors="replace")
    return last_login_state(text, since) == "Logged On"


def ensure_steam_signed_in(
    prefix: Path,
    wine: str,
    steam_exe: Path,
    launch_env: dict[str, str],
    log_path: Path,
    timeout: float = 180,
) -> str | None:
    """Start Windows Steam if needed and wait for sign-in. Returns a blocker or None."""
    since = None
    if not steam_running(prefix):
        since = datetime.now().replace(microsecond=0)
        env = {key: value for key, value in launch_env.items() if key in STEAM_ENV_KEYS}
        log_path.parent.mkdir(parents=True, exist_ok=True)
        with log_path.open("wb") as log_file:
            subprocess.Popen(
                [wine, str(steam_exe), "-silent"],
                cwd=prefix,
                env={**os.environ, **env},
                stdout=log_file,
                stderr=subprocess.STDOUT,
                start_new_session=True,
            )
        print("Started Windows Steam. Waiting for it to sign in; if a Steam window asks, sign in there.")
    elif not steam_signed_in(prefix):
        print("Windows Steam is open but not signed in. Sign in there; waiting.")

    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if steam_signed_in(prefix, since):
            return None
        time.sleep(2)
    return "Windows Steam is not signed in. Sign in to Steam in the wrapper, then launch again."
