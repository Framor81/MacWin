from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class SteamAppManifest:
    app_id: int
    name: str
    install_dir: str
    state_flags: str
    path: Path


class AcfParser:
    def __init__(self, text: str) -> None:
        self.tokens = tokenize_acf(text)
        self.index = 0

    def parse(self) -> dict[str, object]:
        result: dict[str, object] = {}
        while self.index < len(self.tokens):
            key = self.next_token()
            result[key] = self.parse_value()
        return result

    def parse_value(self) -> object:
        token = self.next_token()
        if token != "{":
            return token

        result: dict[str, object] = {}
        while self.peek_token() != "}":
            key = self.next_token()
            result[key] = self.parse_value()
        self.next_token()
        return result

    def next_token(self) -> str:
        if self.index >= len(self.tokens):
            raise ValueError("Unexpected end of ACF data")
        token = self.tokens[self.index]
        self.index += 1
        return token

    def peek_token(self) -> str:
        if self.index >= len(self.tokens):
            raise ValueError("Unexpected end of ACF data")
        return self.tokens[self.index]


def tokenize_acf(text: str) -> list[str]:
    tokens: list[str] = []
    index = 0
    while index < len(text):
        char = text[index]
        if char.isspace():
            index += 1
            continue
        if char in "{}":
            tokens.append(char)
            index += 1
            continue
        if char == '"':
            value, index = read_quoted_string(text, index + 1)
            tokens.append(value)
            continue
        raise ValueError(f"Unexpected character in ACF data: {char!r}")
    return tokens


def read_quoted_string(text: str, index: int) -> tuple[str, int]:
    chars: list[str] = []
    while index < len(text):
        char = text[index]
        if char == "\\":
            if index + 1 >= len(text):
                raise ValueError("Unexpected escape at end of ACF string")
            chars.append(text[index + 1])
            index += 2
            continue
        if char == '"':
            return "".join(chars), index + 1
        chars.append(char)
        index += 1
    raise ValueError("Unterminated ACF string")


def parse_acf(text: str) -> dict[str, object]:
    return AcfParser(text).parse()


def load_app_manifest(path: Path) -> SteamAppManifest:
    parsed = parse_acf(path.read_text(encoding="utf-8"))
    app_state = parsed.get("AppState")
    if not isinstance(app_state, dict):
        raise ValueError(f"{path}: missing AppState object")

    return SteamAppManifest(
        app_id=int(str(app_state.get("appid", "0"))),
        name=str(app_state.get("name", "")),
        install_dir=str(app_state.get("installdir", "")),
        state_flags=str(app_state.get("StateFlags", "")),
        path=path,
    )
