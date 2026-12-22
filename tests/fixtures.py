"""Disposable integration fixtures. No test books or settings are installed."""
import sys
import json
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED, ZIP_STORED

assets = Path(__file__).parent / "fixtures"
out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
chapters = ["Ночь первая", "Ночь вторая", "История Настеньки", "Ночь третья", "Ночь четвёртая", "Утро"]
excerpt = (assets / "excerpt.xhtml").read_text().strip()

for i, (title, author, _) in enumerate(json.loads((assets / "library.json").read_text()), 1):
    with ZipFile(out / f"{i:02} {title}.epub", "w", ZIP_DEFLATED) as book:
        book.writestr("mimetype","application/epub+zip", compress_type=ZIP_STORED)
        book.writestr("META-INF/container.xml",'''<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
<rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>''')
        items,spine,toc = "","",""
        for j,name in enumerate(chapters,1):
            items += f'<item id="p{j}" href="p{j}.xhtml" media-type="application/xhtml+xml"/>'
            spine += f'<itemref idref="p{j}"/>'
            toc += f'<navPoint id="n{j}" playOrder="{j}"><navLabel><text>{name}</text></navLabel><content src="p{j}.xhtml"/></navPoint>'
            book.writestr(f"p{j}.xhtml",f'<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml" xml:lang="ru"><head><title>{name}</title></head><body><h1>{name}</h1>{excerpt*4}</body></html>')
        book.writestr("toc.ncx",f'<?xml version="1.0" encoding="utf-8"?><ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head/><docTitle><text>{title}</text></docTitle><navMap>{toc}</navMap></ncx>')
        ext="png" if (assets/f"{i}.png").exists() else "svg"
        book.write(assets/f"{i}.{ext}",f"cover.{ext}")
        book.writestr("book.opf",f'''<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="bookid">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
<dc:identifier id="bookid">books-tests-{i}</dc:identifier><dc:language>ru</dc:language>
<dc:title>{title}</dc:title><dc:creator>{author}</dc:creator><meta name="cover" content="cover"/></metadata>
<manifest><item id="cover" href="cover.{ext}" media-type="image/{'svg+xml' if ext=='svg' else 'png'}"/>
<item id="toc" href="toc.ncx" media-type="application/x-dtbncx+xml"/>{items}</manifest>
<spine toc="toc">{spine}</spine></package>''')
sub=out/'Загрузки'
sub.mkdir(exist_ok=True)
(sub/'Статья.txt').write_text("Статья\n\n" + ("Ещё одна страница для чтения. " * 200))
# Minimal 3-page, unencrypted PDF for MuPDF and KOPT navigation.
objects = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Count 3 /Kids [3 0 R 4 0 R 5 0 R] >>"]
for i in range(3):
    link = f"/Annots [<< /Type /Annot /Subtype /Link /Rect [42 63 119 80] /Border [0 0 0] /Dest [{3+(i+1)%3} 0 R /Fit] >>]"
    objects.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 360 480] /Resources << /Font << /F1 6 0 R >> >> {link} /Contents {7+i} 0 R >>")
objects.append("<< /Type /Font /Subtype /Type1 /BaseFont /Times-Roman >>")
for i in range(3):
    # KOPT falls back to OCR on a single line. Keep several genuine lines
    # with known positions and an internal link near the bottom margin.
    title,lines=[
        ("The embankment", ["At midnight the water still held the light of day.",
                            "The last boat turned at the bridge and disappeared.",
                            "A bench by the water was empty.", "I sat there to finish my book."]),
        ("On the bridge", ["The man beside me was drawing the river.",
                          "He had left the middle of the page entirely blank.",
                          "When I looked again, I saw that it was the sky.",
                          "Neither of us wanted to go home."]),
        ("First light", ["On the walk back I passed a baker opening his door.",
                         "For the first time in hours I could see my shadow.",
                         "When I opened the book again I found a drawing",
                         "of the bridge between the last two pages."]),
    ][i]
    s=f"BT /F1 18 Tf 42 400 Td (Paperwhite / PDF / {i+1}) Tj ET\n"
    s+="0.6 w 42 386 m 318 386 l S\n"
    s+=f"BT /F1 25 Tf 42 330 Td ({title}) Tj ET\n"
    for j,line in enumerate(lines):
        s+=f"BT /F1 12 Tf 42 {281-j*20} Td ({line}) Tj ET\n"
    s+=f"BT /F1 12 Tf 42 68 Td (Go to page {(i+1)%3+1}) Tj ET\n"
    s+="0.45 w 42 65 m 106 65 l S\n"
    objects.append(f"<< /Length {len(s)} >>\nstream\n{s}endstream")
buf="%PDF-1.4\n"
offsets=[]
for i,obj in enumerate(objects,1):
    offsets.append(len(buf))
    buf+=f"{i} 0 obj\n{obj}\nendobj\n"
xref=len(buf)
buf+=f"xref\n0 {len(objects)+1}\n0000000000 65535 f \n"+''.join(f"{off:010} 00000 n \n" for off in offsets)
buf+=f"trailer\n<< /Root 1 0 R /Size {len(objects)+1} >>\nstartxref\n{xref}\n%%EOF\n"
(out/"09 Pages.pdf").write_bytes(buf.encode("ascii"))
# A hidden folder keeps the baseline library identical in every test.
# These fixtures exercise providers directly, even in the file manager's
# default configuration that hides unsupported files and dot-directories.
import struct
formats = out / ".formats"
formats.mkdir(exist_ok=True)
(formats / "Example.fb2").write_text(
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0">'
    '<description><title-info><genre>prose_classic</genre><author>'
    '<first-name>Иван</first-name><last-name>Тестов</last-name></author>'
    '<book-title>Рассказ</book-title><lang>ru</lang></title-info></description>'
    '<body><section><title><p>Рассказ</p></title>'
    + '<p>Это пример книги для теста чтения художественной литературы.</p>' * 120
    + '</section></body></FictionBook>')
scan = (assets / "scan.jpg").read_bytes()
with ZipFile(formats / "Comic.cbz","w",ZIP_DEFLATED) as comic:
    for page in range(3):
        comic.writestr(f"page-{page+1}.jpg", scan)
def iff(tag, payload):
    return tag + struct.pack(">I",len(payload)) + payload + (b"\0" if len(payload)%2 else b"")
# An EPUB with one external URI, a real noteref and a non-linear endnote.
with ZipFile(formats/"Links.epub","w",ZIP_DEFLATED) as z, ZipFile(out/"01 Белые ночи.epub") as first:
    for name in ("mimetype","META-INF/container.xml"):
        z.writestr(name,first.read(name),compress_type=ZIP_STORED)
    head='<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="ru"><head><title>Ссылки</title></head>'
    z.writestr("book.opf",'''<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="test">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="test">links</dc:identifier>
<dc:title>Петербург</dc:title><dc:language>ru</dc:language></metadata>
<manifest><item id="p1" href="first.xhtml" media-type="application/xhtml+xml"/>
<item id="p2" href="end.xhtml" media-type="application/xhtml+xml"/></manifest>
<spine><itemref idref="p1"/><itemref idref="p2" linear="no"/></spine></package>''')
    z.writestr("first.xhtml",head+'<body><p>Ссылка на <a href="https://example.invalid/book">издание</a>.</p><p>Город Петербург <a href="end.xhtml#note" role="doc-noteref" epub:type="noteref">[1]</a>.</p>'+excerpt*2+'</body></html>')
    z.writestr("end.xhtml",head+'<body><aside id="note" role="doc-footnote" epub:type="footnote"><p>Северная столица России.</p></aside></body></html>')
# Use a font from the verified SDL distribution, never an installed system font.
font = Path(__file__).resolve().parents[1]/".work/linux/lib/koreader/fonts/freefont/FreeSans.ttf"
with ZipFile(formats/"Fonts.epub","w",ZIP_DEFLATED) as z, ZipFile(formats/"Links.epub") as first:
    for name in first.namelist():
        body=first.read(name)
        if name=="book.opf":
            body=body.replace(b"</manifest>",b'<item id="font" href="book.ttf" media-type="application/vnd.ms-opentype"/><item id="css" href="book.css" media-type="text/css"/></manifest>').replace(b'>links<',b'>embedded-fonts<')
        if name.endswith('.xhtml'):
            body=body.replace(b"</head>",b'<link rel="stylesheet" type="text/css" href="book.css"/></head>')
        z.writestr(name,body,compress_type=ZIP_STORED if name=="mimetype" else ZIP_DEFLATED)
    z.writestr("book.css",b"@font-face{font-family:'Library';src:url(book.ttf);} body, p {font-family: 'Library';}")
    z.write(font, "book.ttf")
# Single-page DjVu: INFO plus a background raster.
info = struct.pack(">HHBB",600,800,24,0) + struct.pack("<HBB",300,22,1)
(formats / "Scan.djvu").write_bytes(b"AT&T"+iff(b"FORM", b"DJVU"+iff(b"INFO",info)+iff(b"BGjp",scan)))
# Local StarDict source used via the release's own sdcv executable.
dictionary = formats / "dict"
dictionary.mkdir(exist_ok=True)
entries = {"мечтатель":"Человек, который любит мечтать, склонен к мечтам.",
           "ночь":"Время от заката солнца до восхода.",
           "петербург":"Город на берегах Невы."}
payload, idx = b"", b""
for word, definition in sorted(entries.items()):
    encoded = definition.encode()
    idx += word.encode() + b"\0" + struct.pack(">II",len(payload),len(encoded))
    payload += encoded
(dictionary / "books.dict").write_bytes(payload)
(dictionary / "books.idx").write_bytes(idx)
(dictionary / "books.ifo").write_text(
    "StarDict's dict ifo file\nversion=2.4.2\nbookname=Толковый словарь\n"
    f"wordcount={len(entries)}\nidxfilesize={len(idx)}\nsametypesequence=m\n")

import hashlib
for case in ("bad", "escape", "valid"):
    dest = out / ".updates" / case
    previous = dest / "plugins/books.koplugin"
    previous.mkdir(parents=True, exist_ok=True)
    (previous / "old").write_text("old")
    archive = dest / "APL-Books.zip"
    with ZipFile(archive, "w") as z:
        for part in ("main.lua", "_meta.lua", "books/locale.lua"):
            z.writestr("koreader/plugins/books.koplugin/" + part, "return {}")
        if case == "escape":
            z.writestr("koreader/plugins/books.koplugin/../stray.lua", "return {}")
    digest = "0"*64 if case == "bad" else hashlib.sha256(archive.read_bytes()).hexdigest()
    (dest / "SHA256SUMS").write_text(digest + "  APL-Books.zip\n")
