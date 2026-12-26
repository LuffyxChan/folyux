#!/usr/bin/env python3
"""Creates small sample files for the app tests: sample.cbz, sample.epub, sample.pdf."""
import struct, sys, zipfile, zlib
from pathlib import Path

out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)

def png(w, h, bars):
    """White page with a frame and `bars` black bars, so that each page is recognisable."""
    rows = []
    for y in range(h):
        row = bytearray(b"\xff" * w)
        if y < 8 or y >= h - 8:
            row = bytearray(w)
        else:
            row[:8] = row[-8:] = bytes(8)
            if 60 <= y < 60 + bars * 60 and (y - 60) % 60 < 30:
                row[60:w - 60] = bytes(w - 120)
        rows.append(b"\0" + bytes(row))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows))) + chunk(b"IEND", b"")

with zipfile.ZipFile(out / "sample.cbz", "w") as z:
    for i in range(1, 10):
        z.writestr(f"{i:03}.png", png(800, 1200, i))

def half(side, w=800, h=1200):
    """One half of a drawing across two pages: an uneven pattern runs over the given edge."""
    rows = []
    for y in range(h):
        row = bytearray(b"\xff" * w)
        if (y // 31 * 7) % 5 < 2:
            row[0 if side == "left" else w - 500:500 if side == "left" else w] = bytes(500)
        rows.append(b"\0" + bytes(row))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows))) + chunk(b"IEND", b"")

def comic(name, pages):
    path = out / name; path.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(path, "w") as z:
        for i, data in enumerate(pages, 1):
            z.writestr(f"{i:03}.png", data)

plain = lambda i: png(800, 1200, i)
# Read right to left: page 3 is on the left of page 2. Page 5 already holds two pages.
comic("series/ch1.cbz", [plain(1), half("left"), half("right"), plain(4), png(1600, 1200, 5), plain(6), plain(7), plain(8)])
comic("series/ch2.cbz", [plain(i) for i in range(1, 7)])
# Read left to right: page 3 is on the right of page 2.
comic("western/ch1.cbz", [plain(1), half("right"), half("left"), plain(4), plain(5)])

with zipfile.ZipFile(out / "sample.epub", "w") as z:
    z.writestr("mimetype", "application/epub+zip")
    z.writestr("META-INF/container.xml", '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="c.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
    z.writestr("c.opf", '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="i"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Sample</dc:title><dc:identifier id="i">1</dc:identifier><dc:language>en</dc:language></metadata><manifest><item id="a" href="a.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/></spine></package>')
    z.writestr("a.xhtml", '<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Sample</title></head><body>' + "".join(f"<h1>Chapter {c}</h1>" + "<p>The quick brown fox jumps over the lazy dog, again and again. </p>" * 60 for c in range(1, 6)) + "</body></html>")

objs = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Count 4 /Kids [4 0 R 6 0 R 8 0 R 10 0 R] >>", "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
for i in range(4):
    text = f"BT /F1 40 Tf 80 600 Td (Sample page {i + 1}) Tj ET"
    objs += [f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 3 0 R >> >> /Contents {5 + 2 * i} 0 R >>", f"<< /Length {len(text)} >>\nstream\n{text}\nendstream"]
pdf, offs = b"%PDF-1.4\n", []
for n, o in enumerate(objs, 1):
    offs.append(len(pdf)); pdf += f"{n} 0 obj\n{o}\nendobj\n".encode()
start = len(pdf)
pdf += f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n".encode() + b"".join(f"{o:010} 00000 n \n".encode() for o in offs)
pdf += f"trailer << /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n".encode()
(out / "sample.pdf").write_bytes(pdf)
(out / "cover.png").write_bytes(png(300, 450, 3))


# Pages with panels: 1: two, one, two. 2: a tall one at the right, two at the left. 3: one drawing without gaps.
# 4: two with a slanted gap above a wide one, and a speech bubble over the straight gap. 5: like 2 with black gaps. 6 + 7: a drawing. 8: one.
def panels(shapes, w=800, h=1200, back=255):
    import random
    rnd, rows = random.Random(len(shapes)), [bytearray([back]) * w for _ in range(h)]
    for shape in shapes:
        x0, y0, x1, y1 = shape[:4]
        slant = shape[4] if len(shape) > 4 else (0, 0)
        for y in range(y0, y1):
            part = (y - y0) / (y1 - y0)
            a, b = int(x0 + slant[0] * part), int(x1 + slant[1] * part)
            row = rows[y]
            if y < y0 + 5 or y >= y1 - 5:
                row[a:b] = bytes(b - a)
            else:
                row[a:b] = bytes([235 if (y // 40) % 3 else 140]) * (b - a)
                row[a:a + 5] = row[b - 5:b] = bytes(5)
    return rows

def bubble(rows, cx, cy, rx, ry):
    for y in range(cy - ry, cy + ry):
        half = int(rx * (1 - ((y - cy) / ry) ** 2) ** 0.5)
        rows[y][cx - half:cx + half] = b"\xff" * (2 * half)
        rows[y][cx - half - 4:cx - half] = rows[y][cx + half:cx + half + 4] = bytes(4)
    return rows

def image(rows):
    w, h = len(rows[0]), len(rows)
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(b"\0" + bytes(r) for r in rows))) + chunk(b"IEND", b"")

tall = [(420, 40, 760, 1160), (40, 40, 400, 560), (40, 580, 400, 1160)]
splash = [bytearray(255 if (x // 60 + y // 90) % 3 else 60 for x in range(800)) for y in range(1200)]
for row in splash: row[:3] = row[-3:] = bytes(3)
comic("series/panels.cbz", [
    image(panels([(410, 40, 760, 400), (40, 40, 390, 400), (40, 420, 760, 760), (410, 780, 760, 1160), (40, 780, 390, 1160)])),
    image(panels(tall)), image(splash),
    image(bubble(panels([(40, 40, 340, 600, (0, 120)), (365, 40, 760, 600, (120, 0)), (40, 630, 760, 1160)]), 560, 615, 90, 60)),
    image(panels(tall, back=0)), half("left"), half("right"), image(panels([(40, 40, 760, 1160)])),
])

# One drawing over two pages, 1600 wide, with a slanted gap between its right side and the rest.
edge = lambda y: 950 + (y - 40) * 70 // 1120
wide = lambda x0, y0, x1, y1: (x0, y0, x1, y1, (0, edge(y1) - edge(y0)))
both = panels([
    (edge(40) + 25, 40, 1560, 780, (edge(780) - edge(40), 0)), (1390, 800, 1560, 1160), (1215, 800, 1370, 1160), (edge(800) + 25, 800, 1195, 1160, (edge(1160) - edge(800), 0)),
    wide(310, 40, edge(40), 900), (40, 40, 290, 450), (40, 465, 290, 640), (40, 655, 290, 900), wide(40, 925, edge(925), 1160)], w=1600)
both = [bytearray(row.replace(b"\xeb", b"\xb4")) for row in both] # grey inside, not nearly white
# Something uneven where the pages meet, so that they look alike there.
for y in range(60, 880):
    if (y // 31 * 7) % 5 < 2: both[y][640:960] = bytes(320)
comic("series/spread.cbz", [image([row[800:] for row in both]), image([row[:800] for row in both]), image(panels(tall)), image(panels(tall))])
