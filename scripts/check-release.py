"""Check a MacWin release zip before publishing it.

The zip may hold only the app's own files: two arm64 executables, Info.plist,
the icon, the game profiles and the code signature. No game files, Windows
DLLs or executables, Wine, prefixes or account data.

Usage: python3 scripts/check-release.py DIST_DIR [--write-checksums]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import zipfile
from pathlib import Path, PurePosixPath

ALLOWED = {
    "MacWin.app/Contents/Info.plist",
    "MacWin.app/Contents/MacOS/MacWin",
    "MacWin.app/Contents/Helpers/macwin",
    "MacWin.app/Contents/Resources/AppIcon.icns",
    "MacWin.app/Contents/_CodeSignature/CodeResources",
}
EXECUTABLES = {"MacWin.app/Contents/MacOS/MacWin", "MacWin.app/Contents/Helpers/macwin"}
PROFILES = "MacWin.app/Contents/Resources/profiles/"
REQUIRED_PROFILES = {"repentance.json", "meccha-chameleon.json"}
MACHO_ARM64 = bytes.fromhex("cffaedfe0c000001")  # 64-bit Mach-O, CPU type arm64
MAX_BYTES = 10_000_000


def check_member(name: str, data: bytes) -> None:
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts:
        raise ValueError(f"Unsafe archive path: {name}")
    if name.startswith(PROFILES):
        if path.parent != PurePosixPath(PROFILES) or path.suffix != ".json":
            raise ValueError(f"Unexpected file among profiles: {name}")
        json.loads(data)
        return
    if name not in ALLOWED:
        raise ValueError(f"Unexpected file in release: {name}")
    if name in EXECUTABLES and not data.startswith(MACHO_ARM64):
        raise ValueError(f"Not an arm64 macOS executable: {name}")


def check_zip(path: Path) -> None:
    with zipfile.ZipFile(path) as archive:
        files = [item for item in archive.infolist() if not item.is_dir()]
        for item in files:
            check_member(item.filename, archive.read(item))
    names = {item.filename for item in files}
    missing = (ALLOWED - names) | {PROFILES + p for p in REQUIRED_PROFILES} - names
    if missing:
        raise ValueError(f"Missing from {path.name}: {sorted(missing)}")
    size = sum(item.file_size for item in files)
    if size > MAX_BYTES:
        raise ValueError(f"{path.name} unpacks to {size} bytes; expected under {MAX_BYTES}")
    print(f"Checked {path.name}: {len(files)} files, {size // 1024} KB unpacked; only MacWin's own files.")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("--write-checksums", action="store_true")
    args = parser.parse_args()
    # MacWin-<version>.zip for the updater, and the same zip as MacWin.zip for the README's direct link.
    zips = sorted(args.directory.glob("MacWin-*.zip")) + sorted(args.directory.glob("MacWin.zip"))
    if not any(path.name != "MacWin.zip" for path in zips):
        parser.error("No MacWin-*.zip found. Run scripts/build-app.sh first.")
    for path in zips:
        check_zip(path)
    if args.write_checksums:
        lines = [f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n" for path in zips]
        (args.directory / "SHA256SUMS").write_text("".join(lines), encoding="ascii")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
