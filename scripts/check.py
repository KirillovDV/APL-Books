#!/usr/bin/env python3
"""Black-box integration tests in the official KOReader SDL runtime."""
from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import tempfile
from pathlib import Path

from fetch import CACHE, ROOT, TAG, fetch, sha

EPUB = "01 Белые ночи.epub"
CASES = {
    "welcome": (),
    "update": (),
    "aiinstalled": (),
    "aibounds": (),
    "aionline": (),
    "aicommands": (EPUB,),
    "aianalysis": (EPUB,),
    "aiinventory": (EPUB,),
    "aihelp": (EPUB,),
    "ainotebook": (EPUB,),
    "ainavigation": (),
    "aiattachment": (EPUB,),
    "aiload": (),
    "aiword": (EPUB,),
    "aifile": (),
    "aitranslate": (EPUB,),
    "aipdf": ("09 Pages.pdf",),
    "aiarticle": (EPUB,),
    "aicards": (EPUB,),
    "aiauto": (EPUB,),
    "aisessions": (),
    "aipin": (),
    "aieditors": (EPUB,),
    "aicontext": (EPUB,),
    "aigeneral": (),
    "aistream": (EPUB,),
    "aiprompt": (EPUB,),
    "aihistory": (EPUB,),
    "aifeatures": (EPUB,),
    "aichat": (EPUB,),
    "aimenu": (EPUB,),
    "aimissing": (EPUB,),
    "assistantoriginal": (EPUB,),
    "wifistatus": (), "wifireader": (EPUB,),
    "metadata": (), "library": (), "files": (), "restore": (), "catalog": (), "commands": (), "control": (),
    "stats": (), "reader": (), "touch": (EPUB,), "contacts": (EPUB,), "damage": (EPUB,), "damagepdf": ("09 Pages.pdf",), "pdftext": ("09 Pages.pdf",), "raster": (EPUB,), "ink": (EPUB,), "rapid": (EPUB,), "redirects": (EPUB,), "organize": (EPUB,), "readertools": (EPUB,), "shelf": (EPUB,), "indicators": (EPUB,), "find": (EPUB,), "touchpdf": ("09 Pages.pdf",), "navigation": (EPUB,), "selection": (EPUB,), "prompt": (EPUB,), "dictionary": (EPUB,),
    "themes": (EPUB,), "css": (".formats/Links.epub",), "gestures": (EPUB,), "sleep": (EPUB,), "sleepalbum": (EPUB,), "sleepcover": (EPUB,), "sleepfiles": (), "finish": (EPUB,), "pdf": ("09 Pages.pdf",),
    "inventory": (), "menus": (), "providers": (), "notebook": (), "alerts": (), "lookups": (), "transfer": (), "guide": (), "wifi": (), "sync": ("09 Pages.pdf",), "formats": (), "extension": (), "bluetooth": (), "services": (), "archive": (), "words": (), "qr": (), "timer": (), "bookstats": (EPUB,), "chapters": (EPUB,), "links": (".formats/Links.epub",),
    "basic": ("", "basic"), "light": ("", "light"), "classic": ("", "classic"),
    "fresh": ("", "fresh"), "installed": (), "disabled": ("", "disabled"),
    "small": ("", "small"), "medium": ("", "medium"),
}
SIZES = {"small": (600, 800), "medium": (768, 1024)}
FAILED = re.compile(r"^(?:FAILED|.*\b(?:ERROR|ERR)\b|.*\bWARN +Books:|stack traceback:)", re.M)


def check(key, plugin, run_dir):
    args = CASES[key]
    case, profile = key, "default"
    start = args[0] if args else ""
    size = (1272, 1696)
    if len(args) > 1:
        if args[1] == "disabled":
            case, profile = "installed", "disabled"
        elif args[1] in SIZES:
            case, size = "resolution", SIZES[args[1]]
        else:
            case, profile = "profiles", args[1]
    published = run_dir / "shots" / key
    published.mkdir(parents=True, exist_ok=True)
    # A fresh mount prevents a failed screen capture from matching an old PNG.
    fresh = tempfile.TemporaryDirectory(dir=published)
    shots = Path(fresh.name)
    env = {**os.environ, "FIXTURES_READY": "1", "PLUGIN_DIR": str(plugin), "TEST_PROFILE": profile,
           "WIDTH": str(size[0]), "HEIGHT": str(size[1]), "SHOT_DIR": str(shots)}
    log = run_dir / "logs" / f"{key}.log"
    start_time = time.monotonic()
    print(f"START {key}", flush=True)
    with log.open("wb") as output:
        result = subprocess.run(["./scripts/test.sh", case, start], cwd=ROOT, env=env, stdout=output, stderr=subprocess.STDOUT)
    text = log.read_text(errors="replace")
    problems = [l[:350] for l in text.splitlines() if FAILED.match(l)]
    regions = {}
    if case == "ink":
        for line in text.splitlines():
            if line.startswith("REGION\t"):
                _, control, count, fraction, paints = line.split()
                regions[control] = dict(requests=int(count), largest_fraction=float(fraction), repaints=int(paints))
        if set(regions) != {"brightness", "warmth", "settings", "themes", "stepper", "skim"}:
            problems.append("Incomplete e-ink trace")
    panel = {}
    if case in ("damage", "damagepdf"):
        for line in text.splitlines():
            if line.startswith("PANEL\t"):
                _, control, frames, requests, mean, peak, paints = line.split()
                panel[control] = dict(frames=int(frames), requests=int(requests),
                                      mean=float(mean), peak=float(peak), repaints=int(paints))
        expected_controls = {"crop"} if case=="damagepdf" else {
            "brightness", "warmth", "settings", "settingWarmth", "themes", "stepper", "skim", "wide", "wideSettings"}
        if set(panel) != expected_controls:
            problems.append("Incomplete panel trace")
    passed = not result.returncode and not problems and "ALL PASSED " + case in text
    assertions = re.findall(r"^PASS\s+([^\n]+)", text, re.M)
    names = sorted(set(re.findall(r"^SHOT\s+([^\s]+)", text, re.M)) - {"failure"})
    hashes = {}
    wanted = [name + ".png" for name in names]
    if key == "inventory":
        wanted.append("registry.json")
    for name in wanted:
        path = shots / name
        if path.parent != shots or path.is_symlink() or not path.is_file() or not path.stat().st_size:
            problems.append(f"missing output {name}")
            passed = False
        else:
            hashes[name] = sha(path)
    for p in shots.iterdir():
        if p.is_file() and (p.name == "registry.json" or p.suffix == ".png"):
            p.replace(published / p.name)
    fresh.cleanup()
    elapsed = round(time.monotonic() - start_time, 2)
    print(f"{'PASS' if passed else 'FAIL'} {key} ({len(assertions)} checks, {len(names)} images, {elapsed}s)", flush=True)
    if not passed:
        print("\n".join(problems[:5]) or text[-650:], flush=True)
    return key, {"pass": passed, "assertions": assertions, "screens": names, "size": list(size),
                 "profile": profile, "start": start, "issues": problems, "duration": elapsed, "outputs": hashes, "regions": regions, "panel": panel}


def fingerprints(root):
    return {p.relative_to(root).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(root.rglob("*")) if p.is_file() and p.suffix in (".lua", ".svg", ".png")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cases", nargs="*")
    parser.add_argument("-j", "--jobs", type=int, default=2)
    parser.add_argument("--packaged", action="store_true")
    parser.add_argument("--name", default="qa")
    args = parser.parse_args()
    if not re.fullmatch(r"[\w-]+", args.name):
        parser.error("invalid run name")
    chosen = args.cases or list(CASES)
    if len(set(chosen)) != len(chosen):
        parser.error("duplicate scenario")
    if set(chosen) - CASES.keys():
        parser.error(f"unknown cases: {sorted(set(chosen) - CASES.keys())}")
    fetch("linux")
    if any(key.startswith(("assistant", "ai")) for key in chosen):
        fetch("assistant")
    plugin = Path((CACHE / "installed.txt").read_text().strip()) if args.packaged else ROOT / "books.koplugin"
    if not (plugin / "main.lua").is_file():
        parser.error("plugin not available")
    expected = fingerprints(plugin)
    runtime = (CACHE / "linux/lib/koreader/git-rev").read_text().strip()
    if runtime != TAG:
        parser.error(f"unexpected Linux build {runtime}")
    subprocess.run([sys.executable, "tests/fixtures.py", str(CACHE / "fixtures")], cwd=ROOT, check=True)
    work = CACHE / args.name
    (work / "logs").mkdir(parents=True, exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        results = dict(pool.map(lambda key: check(key, plugin, work), chosen))
    if fingerprints(plugin) != expected:
        raise RuntimeError("Plugin changed during test run, repeat with --packaged")
    report = {"from_package": args.packaged, "upstream": runtime, "files": expected, "tests": results}
    (work / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    passes = sum(t["pass"] for t in results.values())
    print(f"{passes} / {len(results)} passed, results in {work}")
    return int(passes != len(results))


if __name__ == "__main__":
    sys.exit(main())
