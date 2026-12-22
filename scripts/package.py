"""Build the installable plugin and unpack a fresh copy for integration tests."""
from pathlib import Path
import hashlib, re, tempfile, zipfile
root = Path(__file__).resolve().parents[1]
src = root / "books.koplugin"
dist = root / "dist"
dist.mkdir(exist_ok=True)
work = root / ".work"
work.mkdir(exist_ok=True)
version = re.search(r'version = "([^"]+)"', (src / "_meta.lua").read_text())[1]
prefix = "koreader/plugins/books.koplugin/"
target = dist / "APL-Books.zip"
with zipfile.ZipFile(target, "w") as z:
    for f in [root / "LICENSE", *sorted(src.rglob("*"))]:
        assert not f.is_symlink()
        if f.is_dir() or f.name == ".DS_Store":
            continue
        assert f.name == "LICENSE" or f.suffix in {".lua", ".svg", ".png"}
        name = prefix + (f.name if f.name == "LICENSE" else f.relative_to(src).as_posix())
        z.writestr(zipfile.ZipInfo(name), f.read_bytes(), zipfile.ZIP_DEFLATED)
digest = hashlib.sha256(target.read_bytes()).hexdigest()
(dist / "SHA256SUMS").write_text(digest + "  APL-Books.zip\n")
folder = Path(tempfile.mkdtemp(dir=work))
with zipfile.ZipFile(target) as z:
    z.extractall(folder)
(work / "installed.txt").write_text(str(folder / prefix))
print(version, digest)
