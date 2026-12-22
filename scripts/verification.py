"""Write an aggregate report without exporting logs, chat or device data."""
import json
import sys
from pathlib import Path
from check import CASES, ROOT, CACHE, fingerprints
from fetch import sha

data = json.loads(Path(sys.argv[1]).read_text())
tests = data["tests"]
assert data["from_package"] and set(tests)==set(CASES)
assert all(item["pass"] for item in tests.values())
assert data["files"] == fingerprints(ROOT / "books.koplugin")
assert data["files"] == fingerprints(Path((CACHE / "installed.txt").read_text().strip()))
checks = sum(len(item["assertions"]) for item in tests.values())
shots = sum(len(item["screens"]) for item in tests.values())
lines = [f"""# Public beta verification

**{len(tests)} / {len(tests)} scenarios passed** · {checks} assertions · {shots} screenshots captured

KOReader {data['upstream']} · Linux ARM64 · SDL · isolated Docker containers with networking disabled.
The plugin was extracted from the release archive. The test library is synthetic.
Assistant 1.22 uses local responses. The suite includes startup without Assistant.

These results cover software behavior. They do not certify a physical screen, frontlight, battery life, Wi-Fi pairing, Bluetooth, actual suspend or a live AI provider. Screen captures are diagnostic outputs, not pixel-perfect assertions.

[Reproduce the tests](../CONTRIBUTING.md) and then run
`python3 scripts/verification.py .work/full/results.json`.

Archive SHA-256 · `{sha(ROOT / 'dist/APL-Books.zip')}`

## Drag updates

Largest requested update area for each control in the emulator, as a fraction of the panel. This measures requests to KOReader. Display firmware chooses the waveform.

| Control | Requests | Largest region |
| --- | ---: | ---: |"""]
for name, item in tests["ink"]["regions"].items():
    lines.append(f"| {name} | {item['requests']} | {item['largest_fraction']:.2%} |")
lines.extend(["", "## Passing scenarios", "", "| Case | Screen | Checks | Captures |", "| --- | --- | ---: | ---: |"])
for name, item in sorted(tests.items()):
    w,h = item["size"]
    lines.append(f"| {name} | {w}×{h} | {len(item['assertions'])} | {len(item['screens'])} |")
(ROOT / "docs/verification.md").write_text("\n".join(lines)+"\n")
print(lines[0].splitlines()[2])
