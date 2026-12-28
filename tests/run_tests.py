#!/usr/bin/env python3
"""Run the Riftbound script tests.

usage: python tests/run_tests.py [--lua LUA]

Needs a Lua 5.2+ interpreter (CI uses lua5.2, which matches TTS/MoonSharp). Set --lua or
the LUA environment variable if it is not on PATH as `lua`.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIX = ROOT / "tests" / "deckcodes" / "fixtures"
BUILD = ROOT / "build" / "tests"


def lua_literal(v):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, str):
        return json.dumps(v)
    if isinstance(v, list):
        return "{" + ",".join(lua_literal(x) for x in v) + "}"
    if isinstance(v, dict):
        return "{" + ",".join(f"[{json.dumps(k)}]={lua_literal(x)}" for k, x in v.items()) + "}"
    raise TypeError(type(v))


def build_vectors() -> Path:
    vectors = []
    for path in [FIX / "upstream" / "golden.json", FIX / "upstream" / "golden-v6.json", FIX / "oracle.json"]:
        for case in json.loads(path.read_text(encoding="utf-8")):
            d = case["decoded"]
            entry = {
                "name": case["name"],
                "code": case["code"],
                "main": d["mainDeck"],
                "side": d.get("sideboard", []),
                "champ": d.get("chosenChampion"),
                "legends": d.get("additionalLegends"),
            }
            if "input" in case:
                entry["input"] = case["input"]
            vectors.append(entry)
    BUILD.mkdir(parents=True, exist_ok=True)
    out = BUILD / "vectors.lua"
    out.write_text("return " + lua_literal(vectors) + "\n", encoding="utf-8", newline="\n")
    return out


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--lua", default=os.environ.get("LUA", "lua"))
    args = parser.parse_args()
    lua = shutil.which(args.lua) or args.lua
    vectors = build_vectors()
    root = ROOT.as_posix()
    suites = [
        ["tests/deckcodes/test_deckcodes.lua", root, vectors.as_posix()],
        ["tests/deckcodes/test_global_decode.lua", root],
        ["tests/deckcodes/test_end_to_end.lua", root, vectors.as_posix()],
        ["tests/test_workshop_fixes.lua", root],
    ]
    failed = []
    for script, *rest in suites:
        print(f"== {script}", flush=True)
        proc = subprocess.run([lua, str(ROOT / script), *rest])
        if proc.returncode != 0:
            failed.append(script)
    if failed:
        print("FAILED: " + ", ".join(failed))
        return 1
    print("All test suites passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
