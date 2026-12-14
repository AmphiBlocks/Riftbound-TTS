#!/usr/bin/env python3
"""Lint card images in riftbound_jpg/ (stdlib only; used by CI).

Every image:   *.jpg, real JPEG, portrait card aspect (w/h 0.68-0.76), width >= 280 px,
               file name (without .jpg) is a card id in the card library (src/objects/c2d323-*).
New/changed images (vs --base git ref): also need an entry in .piltover_image_sources.json
               (where the art came from); width < 700 px is reported as a warning.

usage: python tools/lint_images.py [--base origin/main]
"""
from __future__ import annotations

import argparse
import json
import re
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IMG_DIR = ROOT / "riftbound_jpg"
SOURCES = IMG_DIR / ".piltover_image_sources.json"
LIBRARY_GLOB = "src/objects/c2d323-*/LuaScript.lua"
ALLOWED_NON_JPG = {"OGN-001-p.png", ".piltover_image_sources.json"}


def jpeg_size(data: bytes):
    if data[:2] != b"\xff\xd8":
        return None
    i = 2
    while i + 9 < len(data):
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        length = struct.unpack(">H", data[i + 2:i + 4])[0]
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            h, w = struct.unpack(">HH", data[i + 5:i + 9])
            return w, h
        i += 2 + length
    return None


def changed_files(base: str):
    out = subprocess.run(
        ["git", "diff", "--name-only", "--diff-filter=AMR", f"{base}...HEAD", "--", "riftbound_jpg"],
        cwd=ROOT, capture_output=True, text=True, check=True,
    ).stdout
    return {Path(p).name for p in out.splitlines() if p.strip()}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", help="git ref to diff against for new-image checks")
    args = parser.parse_args()

    libs = list(ROOT.glob(LIBRARY_GLOB))
    if len(libs) != 1:
        print(f"expected one card library at {LIBRARY_GLOB}, found {len(libs)}")
        return 1
    ids = set(re.findall(r'^\["([^"]+)"\] = \{name=', libs[0].read_text(encoding="utf-8"), flags=re.M))
    sources = json.loads(SOURCES.read_text(encoding="utf-8"))
    new = changed_files(args.base) if args.base else set()

    errors, warnings = [], []
    count = 0
    for path in sorted(IMG_DIR.iterdir()):
        name = path.name
        if path.is_dir() or name in ALLOWED_NON_JPG:
            continue
        if path.suffix != ".jpg":
            errors.append(f"{name}: only .jpg files belong in riftbound_jpg/")
            continue
        count += 1
        card_id = path.stem
        if card_id not in ids:
            errors.append(f"{name}: '{card_id}' is not a card id in the card library (c2d323)")
        size = jpeg_size(path.read_bytes())
        if size is None:
            errors.append(f"{name}: not a valid JPEG (re-save as baseline JPEG; PNG/WebP renamed to .jpg do not load)")
            continue
        w, h = size
        if not 0.68 <= w / h <= 0.76:
            errors.append(f"{name}: {w}x{h} is not a portrait card aspect (expected about 744x1039)")
        if w < 280:
            errors.append(f"{name}: {w}x{h} is too small")
        if name in new:
            if card_id not in sources:
                errors.append(f"{name}: new image needs an entry in riftbound_jpg/.piltover_image_sources.json")
            if w < 700:
                warnings.append(f"{name}: {w}x{h} is low resolution (most cards are 744x1039 or larger)")

    for w in warnings:
        print(f"warning: {w}")
    for e in errors:
        print(f"error: {e}")
    scope = f", {len(new)} new/changed vs {args.base}" if args.base else ""
    print(f"lint_images: {count} images checked{scope}: {len(errors)} errors, {len(warnings)} warnings")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
