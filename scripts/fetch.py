#!/usr/bin/env python3
"""Download and verify official KOReader assets, without needing an API key."""
from __future__ import annotations

import argparse
import hashlib
import shutil
import subprocess
import tarfile
import tempfile
from zipfile import ZipFile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / ".work"
TAG = "v2026.07.1"
BASE = f"https://github.com/koreader/koreader/releases/download/{TAG}/"
ASSISTANT_TAG = "v1.22"
ASSISTANT_URL = "https://github.com/omer-faruq/assistant.koplugin/releases/download/v1.22/"
FILES = {
    "assistant": ("assistant.zip", "assistant.koplugin-v1.22.zip",
                  "821a3dce3b8bc2f23a12013d9412c76cfec96ce6381f86dca13178d6bbc98642"),
    "kindlehf": (
        "kindlehf.zip", f"koreader-kindlehf-{TAG}.zip",
        "3343a916d12f36c01b59df1f65bd83ff5616e6c2a4dfbe919e7fa1400b8b1bbb",
    ),
    "linux": (
        "linux.tar.xz", f"koreader-linux-arm64-{TAG}.tar.xz",
        "68b399a99a88bf3f036f5e8b67d043215a28e11d375cf0823900aef7b1523a0b",
    ),
}


def sha(path):
    with path.open("rb") as reader:
        return hashlib.file_digest(reader, "sha256").hexdigest()


def fetch(key):
    CACHE.mkdir(exist_ok=True)
    name, remote, expected = FILES[key]
    target = CACHE / name
    if not target.is_file():
        with tempfile.TemporaryDirectory(dir=CACHE) as folder:
            tmp = Path(folder) / name
            subprocess.run(["curl", "-fLsS", "--retry", "4", "--max-time", "300",
                            "--proto", "=https", "--proto-redir", "=https",
                            "-o", str(tmp), (ASSISTANT_URL if key == "assistant" else BASE) + remote], check=True)
            if sha(tmp) != expected:
                raise ValueError(f"Bad SHA256 for {remote}")
            tmp.replace(target)
    if sha(target) != expected:
        raise ValueError(f"Unverified file {target}. Move it aside before retrying.")
    print(f"Verified {remote}  {expected}", flush=True)
    if key == "assistant":
        # Only the emulator's temporary HOME gets a configuration. Never
        # read an installed Assistant, its user settings or its providers.
        dest = CACHE / ("assistant-" + expected[:16])
        with ZipFile(target) as archive:
            entries = {n for n in archive.namelist() if not n.endswith("/")}
            if any(not n.startswith("assistant.koplugin/") or ".." in Path(n).parts for n in entries):
                raise ValueError("Invalid Assistant archive path")
            if not dest.exists():
                with tempfile.TemporaryDirectory(dir=CACHE) as folder:
                    staged = Path(folder) / "stage"
                    archive.extractall(staged)
                    staged.rename(dest)
            actual = {p.relative_to(dest).as_posix() for p in dest.rglob("*") if p.is_file()}
            if actual != entries or any((dest / p).is_symlink() or (dest / p).read_bytes() != archive.read(p) for p in entries):
                raise ValueError("Test Assistant was modified")
        return dest / "assistant.koplugin"
    if key == "linux" and not (CACHE / "linux/lib/koreader/luajit").is_file():
        with tempfile.TemporaryDirectory(dir=CACHE) as folder:
            tmp = Path(folder) / "linux"
            with tarfile.open(target, "r:xz") as archive:
                archive.extractall(tmp, filter="data")
            # The runtime tree is mounted read-only during integration tests.
            if not (tmp / "lib/koreader/luajit").is_file():
                raise ValueError("Unexpected Linux archive structure")
            if (CACHE / "linux").exists():
                shutil.copytree(tmp, CACHE / "linux", dirs_exist_ok=True)
            else:
                tmp.replace(CACHE / "linux")
    return target


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", nargs="?", choices=("linux", "kindlehf", "assistant", "all"), default="all")
    choice = parser.parse_args().target
    for platform in FILES if choice == "all" else [choice]:
        fetch(platform)
