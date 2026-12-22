"""Check missing entries, duplicate keys and Lua format placeholders."""
from pathlib import Path
import re

base = Path(__file__).resolve().parents[1] / "books.koplugin"
quoted = r'"((?:[^"\\]|\\.)*)"'
keys = {k for path in base.rglob("*.lua") if "locales" not in path.parts
        for k in re.findall(r'\bL\(' + quoted + r'\)', path.read_text())}
pattern = r'%(?:[-+0 #]*[0-9.]*[cdiouxXeEfgGqs]|%)'
for path in sorted((base / "books/locales").glob("*.lua")):
    rows = re.findall(r'\[\s*'+quoted+r'\s*\]\s*=\s*'+quoted, path.read_text())
    table = dict(rows)
    assert len(rows)==len(table), path
    if path.stem=="en":
        assert keys<=table.keys(), keys-table.keys()
    for k,v in rows:
        assert v and re.findall(pattern,k)==re.findall(pattern,v), (k,v)
    print(path.stem, len(keys & table.keys()), "/", len(keys))
