"""make_files.py OUT_DIR COMIC: a long book with made-up text, and the comic, for the speed test."""
import random, shutil, sys, zipfile, pathlib
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
r = random.Random(1); words = "the of light river stone quiet morning window under garden letter silver walked remember between often captain voice house winter".split()
def para(): return "<p>" + " ".join(r.choice(words) for _ in range(r.randint(40, 120))).capitalize() + ".</p>"
with zipfile.ZipFile(out / "book.epub", "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("mimetype", "application/epub+zip", zipfile.ZIP_STORED)
    z.writestr("META-INF/container.xml", '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="c.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
    n = range(40)
    for i in n: z.writestr(f"{i}.xhtml", f'<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>{i}</title></head><body><h1>Chapter {i+1}</h1>' + "".join(para() for _ in range(45)) + "</body></html>")
    z.writestr("c.opf", '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="i"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Speed test</dc:title><dc:identifier id="i">speed</dc:identifier><dc:language>en</dc:language></metadata><manifest>' + "".join(f'<item id="c{i}" href="{i}.xhtml" media-type="application/xhtml+xml"/>' for i in n) + "</manifest><spine>" + "".join(f'<itemref idref="c{i}"/>' for i in n) + "</spine></package>")
shutil.copy(sys.argv[2], out / "comic.cbz")
