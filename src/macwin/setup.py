"""`macwin setup`: build a Sikarugir wrapper with Windows Steam, ready to sign in.

Every step checks whether it is already done, so setup can be rerun after a failure.
"""
from __future__ import annotations

import os
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tarfile
import time
import urllib.request
from pathlib import Path

from .commands import wrapper_sync_env
from .config import AppPaths, default_app_paths
from .prefixes import (
    attach_sikarugir_wrapper,
    find_windows_steam,
    prefix_path,
    read_prefix_record,
    sikarugir_prefix_path,
    validate_prefix_id,
)
from .steam_session import ensure_steam_signed_in, steam_signed_in

STEAM_INSTALLER_URL = "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe"
STEAM_PROGRAM = "/Program Files (x86)/Steam/steam.exe"
# Sikarugir rewrites CFBundleIdentifier on first run, so a file marks wrappers setup made.
MARKER = "Contents/macwin-setup"
SIKARUGIR_FILES = Path.home() / "Library/Application Support/Sikarugir"
WRAPPERS_DIR = Path.home() / "Applications/Sikarugir"
OPEN_CREATOR = (
    "Open Sikarugir Creator once and let it download its template and engine "
    "(https://github.com/Sikarugir-App/Sikarugir), then run `macwin setup` again."
)


class SetupError(ValueError):
    pass


def newest(paths: list[Path]) -> Path | None:
    return max(paths, key=lambda path: [int(n) for n in re.findall(r"\d+", path.name)], default=None)


def quarantined(path: Path) -> bool:
    if sys.platform != "darwin":
        return False
    result = subprocess.run(["xattr", "-p", "com.apple.quarantine", str(path)], capture_output=True, check=False)
    return result.returncode == 0


def find_sikarugir_files(root: Path) -> tuple[Path, Path]:
    template = newest(list((root / "Template").glob("Template-*.app")))
    engine = newest(list((root / "Engines").glob("*.tar.xz")))
    if template is None or engine is None:
        raise SetupError(f"Sikarugir's template or Wine engine is missing from {root}. {OPEN_CREATOR}")
    for path in (template, engine):
        if quarantined(path):
            raise SetupError(f"{path} is quarantined by macOS. Open it with Sikarugir Creator first; MacWin won't remove quarantine.")
    return template, engine


def read_plist(app: Path) -> dict:
    with (app / "Contents/Info.plist").open("rb") as handle:
        return plistlib.load(handle)


def update_plist(app: Path, values: dict) -> None:
    settings = read_plist(app)
    settings.update(values)
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps(settings))


def made_by_setup(app: Path) -> bool:
    return (app / MARKER).is_file()


def clone_tree(source: Path, target: Path) -> None:
    """Copy a folder as an APFS clone: instant and no extra disk until files change."""
    if sys.platform == "darwin":
        result = subprocess.run(["cp", "-c", "-R", str(source), str(target)], capture_output=True, check=False)
        if result.returncode == 0:
            return
        shutil.rmtree(target, ignore_errors=True)  # partial clone; fall back to a full copy
    shutil.copytree(source, target, symlinks=True)


def unpack(archive_path: Path, target: Path) -> None:
    # macOS's tar is about 2.5x faster than tarfile and refuses absolute or ".." paths.
    if sys.platform == "darwin" and subprocess.run(
        ["/usr/bin/tar", "-xJf", str(archive_path), "-C", str(target)], capture_output=True, check=False
    ).returncode == 0:
        return
    with tarfile.open(archive_path, "r:xz") as archive:
        try:
            archive.extractall(target, filter="data")
        except TypeError:  # Python before 3.12's extraction filters
            archive.extractall(target)


def create_wrapper(template: Path, engine: Path, app: Path, name: str) -> str:
    if app.exists():
        if made_by_setup(app) and (app / "Contents/SharedSupport/wine/bin/wine").exists():
            return "already created"
        raise SetupError(
            f"{app} already exists and wasn't made by `macwin setup`. Pick another --name, "
            "or attach it with `macwin prefix attach-sikarugir --wrapper`."
        )
    # Build beside the final path and rename at the end, so a failed run never leaves a half-made app.
    partial = app.with_name(app.name + ".macwin-partial")
    if partial.exists():
        shutil.rmtree(partial)
    clone_tree(template, partial)
    support = partial / "Contents/SharedSupport"
    unpack(engine, support)
    (support / "wswine.bundle").rename(support / "wine")
    update_plist(partial, {"CFBundleName": name})
    (partial / MARKER).write_text("Created by macwin setup.\n", encoding="utf-8")
    partial.rename(app)
    return f"created {app}"


def prefix_built(prefix: Path) -> bool:
    return all((prefix / name).exists() for name in ("system.reg", "user.reg", "drive_c/windows"))


def build_prefix(app: Path, log_path: Path, timeout: float = 300) -> str:
    prefix = sikarugir_prefix_path(app)
    if prefix_built(prefix):
        return "already built"
    # The launcher builds the prefix in about 20 seconds but never exits, so wait for
    # the registry to be written and settle, then close the launcher ourselves.
    with log_path.open("wb") as log:
        launcher = subprocess.Popen(
            [str(app / "Contents/MacOS/Sikarugir"), "WSS-wineprefixcreate"],
            stdout=log, stderr=subprocess.STDOUT, start_new_session=True,
        )
    deadline = time.monotonic() + timeout
    last_size = -1
    while time.monotonic() < deadline:
        time.sleep(5)
        size = (prefix / "system.reg").stat().st_size if prefix_built(prefix) else -1
        if size > 0 and size == last_size:
            break
        last_size = size
    else:
        raise SetupError(f"The Wine prefix wasn't built within {timeout:.0f} seconds. Log: {log_path}")
    if launcher.poll() is None:
        try:
            os.killpg(launcher.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    return "built"


def valid_installer(path: Path) -> bool:
    if not path.is_file() or not 1_000_000 <= path.stat().st_size <= 20_000_000:
        return False
    with path.open("rb") as handle:
        return handle.read(2) == b"MZ"


def get_steam_installer(installer: Path) -> str:
    if valid_installer(installer):
        return "using the saved copy"
    installer.parent.mkdir(parents=True, exist_ok=True)
    partial = installer.with_name(installer.name + ".part")
    with urllib.request.urlopen(STEAM_INSTALLER_URL, timeout=60) as response, partial.open("wb") as out:
        shutil.copyfileobj(response, out)
    if not valid_installer(partial):
        raise SetupError(f"The download from {STEAM_INSTALLER_URL} isn't a Windows installer. Try again later.")
    partial.rename(installer)
    return f"downloaded from Valve to {installer}"


def wine_env(app: Path) -> dict[str, str]:
    return {
        "WINEPREFIX": str(sikarugir_prefix_path(app)),
        "DYLD_FALLBACK_LIBRARY_PATH": str(app / "Contents/Frameworks"),
        "WINEDEBUG": "-all",
        **wrapper_sync_env(app),
    }


def install_steam(app: Path, installer: Path, log_path: Path) -> str:
    prefix = sikarugir_prefix_path(app)
    result = "already installed"
    if find_windows_steam(prefix) is None:
        with log_path.open("wb") as log:
            subprocess.run(
                [str(app / "Contents/SharedSupport/wine/bin/wine"), str(installer), "/S"],
                cwd=prefix, env={**os.environ, **wine_env(app)},
                stdout=log, stderr=subprocess.STDOUT, timeout=300, check=False,
            )
        if find_windows_steam(prefix) is None:
            raise SetupError(f"Steam's installer finished but steam.exe is missing. Log: {log_path}")
        result = "installed"
    if read_plist(app).get("Program Name and Path") != STEAM_PROGRAM:
        update_plist(app, {"Program Name and Path": STEAM_PROGRAM})
    return result


def run_setup(name: str, prefix_id: str, paths: AppPaths | None = None,
              sikarugir_files: Path = SIKARUGIR_FILES, wrappers_dir: Path = WRAPPERS_DIR) -> str:
    validate_prefix_id(prefix_id)
    paths = paths or default_app_paths()
    app = wrappers_dir / f"{name}.app"
    logs = paths.logs / "setup"
    logs.mkdir(parents=True, exist_ok=True)

    def step(number: int, title: str) -> None:
        print(f"[{number}/6] {title}...", end=" ", flush=True)

    record = read_prefix_record(prefix_path(prefix_id, paths))
    if record and record.wrapper_path and record.wrapper_path != app:
        if find_windows_steam(sikarugir_prefix_path(record.wrapper_path)):
            raise SetupError(
                f"Already set up: prefix '{prefix_id}' uses {record.wrapper_path}, which has Windows Steam. "
                "Launch games with `macwin launch run <game>`. To make a second wrapper, pass --name and --prefix."
            )
        raise SetupError(f"Prefix '{prefix_id}' already uses {record.wrapper_path}. Pass another --prefix.")
    step(1, "Sikarugir files")
    template, engine = find_sikarugir_files(sikarugir_files)
    print(f"{template.name}, {engine.name}")
    step(2, "Wrapper")
    print(create_wrapper(template, engine, app, name))
    step(3, "Wine prefix")
    print(build_prefix(app, logs / f"{prefix_id}-prefix.log"))
    installer = paths.app_support / "installers/SteamSetup.exe"
    step(4, "Steam installer")
    print(get_steam_installer(installer))
    step(5, "Windows Steam")
    print(install_steam(app, installer, logs / f"{prefix_id}-steam-install.log"))

    attach_sikarugir_wrapper(prefix_id, app, paths)
    prefix = sikarugir_prefix_path(app)
    step(6, "Sign in")
    if steam_signed_in(prefix):
        print("already signed in")
    else:
        print("on its first launch Steam updates itself for a few minutes first.")
    blocker = ensure_steam_signed_in(
        prefix, str(app / "Contents/SharedSupport/wine/bin/wine"), find_windows_steam(prefix),
        wine_env(app), logs / f"{prefix_id}-steam.log", timeout=900,
    )
    if blocker:
        raise SetupError(f"{blocker} Then run `macwin setup` again to finish.")
    flag = "" if prefix_id == "steam-main" else f" --prefix {prefix_id}"
    return f"Done. Install your games in Windows Steam, then run `macwin launch run <game>{flag}`."
