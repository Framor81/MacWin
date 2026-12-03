from __future__ import annotations

import argparse
import hashlib
import tarfile
import zipfile
from pathlib import Path, PurePosixPath


REQUIRED_PROFILES = {"repentance.json", "meccha-chameleon.json"}
TEXT_SUFFIXES = {".py", ".md", ".toml", ".txt", ".in", ".json", ".yml", ".yaml", ".sh", ".cfg"}
TEXT_NAMES = {"LICENSE", "Makefile", "PKG-INFO", "METADATA", "WHEEL", "RECORD", ".gitignore"}
FORBIDDEN_PARTS = {"drive_c", "dosdevices", "prefixes", "userdata", ".git", ".env", "__pycache__"}


def check_member(name: str, data: bytes) -> None:
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts:
        raise ValueError(f"Unsafe archive path: {name}")
    if any(part.lower() in FORBIDDEN_PARTS or part.lower().endswith(".app") for part in path.parts):
        raise ValueError(f"Private or runtime content in archive: {name}")
    if path.suffix not in TEXT_SUFFIXES and path.name not in TEXT_NAMES:
        raise ValueError(f"Unexpected release file type: {name}")
    if b"\x00" in data:
        raise ValueError(f"Binary content in source-only release: {name}")


def check_archive(path: Path) -> None:
    names: list[str] = []
    if path.suffix == ".whl":
        with zipfile.ZipFile(path) as archive:
            for item in archive.infolist():
                if item.is_dir():
                    continue
                check_member(item.filename, archive.read(item))
                names.append(item.filename)
    else:
        with tarfile.open(path, "r:gz") as archive:
            for item in archive:
                if item.isdir():
                    continue
                if not item.isfile():
                    raise ValueError(f"Non-file archive member: {item.name}")
                stream = archive.extractfile(item)
                if stream is None:
                    raise ValueError(f"Unreadable archive member: {item.name}")
                with stream:
                    check_member(item.name, stream.read())
                names.append(item.name)

    bundled = {
        PurePosixPath(name).name
        for name in names
        if "macgamebridge/data/profiles/" in name
    }
    if not REQUIRED_PROFILES <= bundled:
        raise ValueError(f"Missing packaged profiles in {path.name}: {sorted(REQUIRED_PROFILES - bundled)}")
    print(f"Checked {path.name}: {len(names)} text files; profiles present; no bundled runtime/game files.")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    parser.add_argument("--write-checksums", action="store_true")
    args = parser.parse_args()
    wheels = sorted(args.directory.glob("*.whl"))
    sources = sorted(args.directory.glob("*.tar.gz"))
    if not wheels or not sources:
        parser.error("Expected both a wheel and a source archive. Run python -m build first.")
    archives = wheels + sources
    for path in archives:
        check_archive(path)
    if args.write_checksums:
        lines = [f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n" for path in archives]
        (args.directory / "SHA256SUMS").write_text("".join(lines), encoding="ascii")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
