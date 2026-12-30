#!/usr/bin/env python3
"""Generate dsh-harmony-assistant's DshGlyphs.ets from DSHA-Image/icons/*.svg.

DSHA-Image is the source of truth for all custom icon artwork. The ArkUI app
draws these small icons with Shape/Path (so they can follow the active theme),
which requires the path data to be embedded in an ArkTS module. This script
extracts the `d` attributes from the SVG sources and writes that generated
module; do not hand-edit DshGlyphs.ets in the main repository.

Usage (from the dsh-harmony-assistant checkout, with DSHA-Image as a submodule):
    python DSHA-Image/scripts/export-glyphs.py
    python DSHA-Image/scripts/export-glyphs.py --output path/to/DshGlyphs.ets
"""

from __future__ import annotations

import argparse
import xml.etree.ElementTree as ET
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUTPUT = REPO_ROOT.parent / "app/entry/src/main/ets/ui/DshGlyphs.ets"

GLYPHS = [
    ("PERMISSION_READ_ONLY", "permission-read-only.svg"),
    ("PERMISSION_WORKSPACE_WRITE", "permission-workspace-write.svg"),
    ("PERMISSION_FULL_ACCESS", "permission-full-access.svg"),
    ("PERMISSION_AUTO_REVIEW", "permission-auto-review.svg"),
    ("PERMISSION_NEUTRAL", "permission-neutral.svg"),
    ("FOLDER_OPEN", "folder-open.svg"),
    ("PRESET_SWIRL", "preset-swirl.svg"),
    ("PRESET_NODES", "preset-nodes.svg"),
]


def path_data(svg_path: Path) -> str:
    root = ET.parse(svg_path).getroot()
    parts = []
    for element in root.iter():
        tag = element.tag.rsplit("}", 1)[-1]
        if tag == "path":
            data = (element.attrib.get("d") or "").strip()
            if data:
                parts.append(data)
    if not parts:
        raise SystemExit(f"no path data in {svg_path}")
    return " ".join(parts)


def quoted(value: str) -> str:
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    icons_dir = REPO_ROOT / "icons"
    lines = [
        "// 本文件由 DSHA-Image/scripts/export-glyphs.py 从 DSHA-Image/icons/*.svg 生成。",
        "// 修改图标请先在 DSHA-Image 子模块更新 SVG 源并运行脚本，不要在本文件手工修改路径。",
        "",
    ]
    for name, filename in GLYPHS:
        lines.append(f"export const {name}: string = {quoted(path_data(icons_dir / filename))}")
        lines.append("")

    output = args.output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {output} ({len(GLYPHS)} glyphs)")


if __name__ == "__main__":
    main()
