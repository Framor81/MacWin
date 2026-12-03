from __future__ import annotations

import re
import time
from dataclasses import dataclass
from pathlib import Path

from .commands import launch_profile, profile_renderer, stop_prefix
from .profiles import GameProfile

GRAPHICS_DLLS = ("d3d9", "d3d10core", "d3d11", "d3d12", "d3d12core", "dxgi", "wined3d", "winemetal")
LOADED = re.compile(r'Loaded L"(?P<path>[^"]+)" at \S+: (?P<kind>\w+)')


@dataclass(frozen=True)
class Diagnosis:
    renderer: str | None
    loaded: dict[str, str]
    d3dmetal_active: bool
    wined3d_fallback: bool

    @property
    def verdict(self) -> str:
        if self.wined3d_fallback:
            return "Wine's built-in graphics (wined3d) were used, so the profile's renderer did not load."
        if not self.loaded:
            return "No Direct3D DLLs loaded. The game may have exited early, or it uses OpenGL or Vulkan."
        if self.renderer == "d3dmetal":
            if self.d3dmetal_active:
                return "D3DMetal loaded and is rendering."
            return "Direct3D loaded, but D3DMetal never reported activity."
        return "Direct3D loaded without falling back to wined3d."


def analyze_log(text: str, renderer: str | None) -> Diagnosis:
    loaded: dict[str, str] = {}
    for match in LOADED.finditer(text):
        path = match["path"].replace("\\\\", "\\")
        name = path.rsplit("\\", 1)[-1].lower().removesuffix(".dll")
        if name in GRAPHICS_DLLS:
            loaded[name] = f"{match['kind']}  {path}"
    return Diagnosis(
        renderer=renderer,
        loaded=loaded,
        d3dmetal_active="[D3DMetal:" in text or "[metal-shaderconverter]" in text,
        wined3d_fallback="wined3d_adapter_create" in text or "wined3d" in loaded,
    )


def run_diagnose(profile: GameProfile, prefix_id: str, seconds: float) -> tuple[Diagnosis, Path | None]:
    result = launch_profile(profile, prefix_id, extra_env={"WINEDEBUG": "+loaddll,-plugplay"})
    if result.summary.status != "started":
        raise SystemExit("Cannot diagnose: " + "; ".join(result.summary.blockers))
    time.sleep(seconds)
    stop_prefix(prefix_id)
    log = Path(result.summary.log_path)
    text = log.read_text(encoding="utf-8", errors="replace")
    return analyze_log(text, profile_renderer(profile)), log


def format_diagnosis(name: str, diagnosis: Diagnosis, log: Path | None) -> str:
    lines = [f"Diagnose: {name}", f"Renderer in profile: {diagnosis.renderer or 'none'}", "", "Graphics DLLs loaded:"]
    lines.extend(f"  {dll:<10} {where}" for dll, where in sorted(diagnosis.loaded.items()))
    if not diagnosis.loaded:
        lines.append("  none")
    lines += [
        "",
        f"D3DMetal activity: {'yes' if diagnosis.d3dmetal_active else 'no'}",
        f"Fell back to wined3d: {'yes' if diagnosis.wined3d_fallback else 'no'}",
        "",
        f"Verdict: {diagnosis.verdict}",
    ]
    if log is not None:
        lines.append(f"Log: {log}")
    return "\n".join(lines)
