#!/usr/bin/env python3
"""A made-up library in a data folder: books, progress, history and statistics.
make_library.py DATA_DIR COVERS_DIR [NUMBER_OF_EXTRA_BOOKS]
Env: LIBRARY_NOW, the time the library counts from. LIBRARY_HISTORY, for pictures.sh: reading all through the year
instead of six days, and finished books spread over it. Without it the tests' library is what it always was."""
import hashlib, os, random, sqlite3, sys, time, zipfile
from pathlib import Path

data, covers, extra = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3]) if len(sys.argv) > 3 else 0
books = [l.rstrip("\n").split("|") for l in open(Path(__file__).parent / "books.txt", encoding="utf-8")]
books += [[f"Collected Letters, Volume {i}", f"Author {i % 90:02}", "Collected Letters" if i % 3 else "", str(i), "", ""] for i in range(1, extra + 1)]
folder = data / "files" / "Books"; folder.mkdir(parents=True); (data / "files" / "Manga").mkdir(); (data / "settings").mkdir(exist_ok=True)
now = int(os.environ.get("LIBRARY_NOW") or time.time()); day = 86400  # pictures.sh sets the clock
db = sqlite3.connect(data / "settings" / "statistics.sqlite3")
db.executescript("""CREATE TABLE book (id integer PRIMARY KEY autoincrement, title text, authors text, notes integer, last_open integer, highlights integer,
 pages integer, series text, language text, md5 text, total_read_time integer, total_read_pages integer);
CREATE TABLE page_stat_data (id_book integer, page integer NOT NULL DEFAULT 0, start_time integer NOT NULL DEFAULT 0, duration integer NOT NULL DEFAULT 0,
 total_pages integer NOT NULL DEFAULT 0, UNIQUE (id_book, page, start_time), FOREIGN KEY(id_book) REFERENCES book(id));
CREATE INDEX page_stat_data_start_time ON page_stat_data(start_time);
CREATE TABLE numbers (number INTEGER PRIMARY KEY);
CREATE VIEW page_stat AS SELECT id_book, page, start_time, duration FROM page_stat_data;
PRAGMA user_version = 20221111;""")
chapter = "".join(f"<p>{l.strip()}</p>" for l in open(Path(__file__).parent / "text.txt", encoding="utf-8"))
history = []
year_start = int(time.mktime((time.localtime(now).tm_year, 1, 1, 0, 0, 0, 0, 0, -1)))
longer_ago = bool(os.environ.get("LIBRARY_HISTORY"))
finished_ago = {2: 9, 3: 81, 10: 187}  # days since a book was finished, instead of its place in the list
ids = {}
for i, (title, author, series, number, part, status) in enumerate(books, 1):
    path = folder / f"{title.replace(';', '').replace(':', '')} - {author}.epub"
    meta = f'<meta name="calibre:series" content="{series}"/><meta name="calibre:series_index" content="{number}"/>' if series else ""
    cover = covers / f"{i}.png"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("mimetype", "application/epub+zip", zipfile.ZIP_STORED)
        z.writestr("META-INF/container.xml", '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="c.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
        has = cover.exists()
        z.writestr("c.opf", f'<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="i"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>{title}</dc:title><dc:creator>{author}</dc:creator><dc:language>en</dc:language><dc:identifier id="i">{i}</dc:identifier>{meta}{"<meta name=" + chr(34) + "cover" + chr(34) + " content=" + chr(34) + "cv" + chr(34) + "/>" if has else ""}</metadata><manifest><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/><item id="t" href="Chapter 1.xhtml" media-type="application/xhtml+xml"/>{"<item id=" + chr(34) + "cv" + chr(34) + " href=" + chr(34) + "cv.png" + chr(34) + " media-type=" + chr(34) + "image/png" + chr(34) + "/>" if has else ""}</manifest><spine toc="ncx"><itemref idref="t"/></spine></package>')
        z.writestr("Chapter 1.xhtml", f'<html xmlns="http://www.w3.org/1999/xhtml"><head><title>{title}</title></head><body><h1>Chapter 1</h1>' + (chapter * 12 if i == 1 else "<p>A short paragraph for the test.</p>" * 40) + "</body></html>")
        z.writestr("toc.ncx", '<?xml version="1.0"?><ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><navMap><navPoint id="n1" playOrder="1"><navLabel><text>Chapter 1</text></navLabel><content src="Chapter 1.xhtml"/></navPoint></navMap></ncx>')
        if has: z.write(cover, "cv.png")
    if not status: continue
    md5 = hashlib.md5(title.encode()).hexdigest()
    sdr = path.with_suffix(".sdr"); sdr.mkdir()
    when = now - i * 7200
    (sdr / "metadata.epub.lua").write_text(f'return {{\n["percent_finished"] = {part},\n["doc_pages"] = 320,\n["partial_md5_checksum"] = "{md5}",\n["summary"] = {{ ["status"] = "{status}", ["modified"] = "{time.strftime("%Y-%m-%d", time.localtime(max(year_start, now - (finished_ago.get(i, i) if longer_ago else i) * day)))}" }},\n}}\n')
    history.append((when, path))
    ids[i] = db.execute("INSERT INTO book (title, authors, last_open, pages, md5, total_read_time, total_read_pages) VALUES (?,?,?,?,?,?,?)", (title, author, when, 320, md5, 200 * 55, 200)).lastrowid
midnight = int(time.mktime(time.localtime(now)[:3] + (0, 0, 0, 0, 0, -1)))
def read_on(ago, book, first, pages, each):
    start = midnight - ago * day + (60 if ago == 0 else 20 * 3600)
    for page in range(pages):
        db.execute("INSERT INTO page_stat_data VALUES (?, ?, ?, ?, 320)", (book, first % 280 + page, start + page * each, each))

if not longer_ago:
    for ago in range(6):
        for page in range(38 if ago == 0 else 20):
            db.execute("INSERT INTO page_stat_data VALUES (1, ?, ?, 66, 320)", (page + ago * 40, midnight - ago * day + 60 + page * 66))
else:
    # Minutes by days ago: six days in a row now, a gap before them, and one longer run of eleven in the summer.
    dice, minutes = random.Random(7), {0: 42, 1: 23, 2: 31, 3: 12, 4: 37, 5: 18}
    summer = range(130, 141)
    run = 0
    for ago in range(7, (midnight - year_start) // day + 1):
        lately = ago < 30
        read = ago in summer or (ago not in (summer.start - 1, summer.stop) and run < 7 and dice.random() < (0.6 if lately else 0.3))
        run = run + 1 if read else 0
        if read: minutes[ago] = dice.choice((11, 17, 24, 29, 36, 46) if lately else (8, 11, 14, 17, 21, 26))
    # Which book was open: the one read now lately, the others before it.
    turns = [(20, 1), (45, 6), (80, 3), (120, 8), (185, 10), (260, 4), (400, 2)]
    for ago, spent in minutes.items():
        if year_start <= midnight - ago * day:
            book = ids[next(number for until, number in turns if ago < until)]
            read_on(ago, book, ago * 47, *((round(spent * 60 / 55), 55) if ago else (spent, 60)))  # today: exactly 42 minutes
if (covers / "comic").is_dir():
    local = data / "files" / "Manga" / "Willow Ferry 01.cbz"  # the manga that is a file; its cover is KOReader's "custom cover"
    with zipfile.ZipFile(local, "w") as z:
        for n in range(1, 5): z.write(covers / "comic" / f"{n}.png", f"{n:03}.png")
    local.with_suffix(".sdr").mkdir()
    (local.with_suffix(".sdr") / "cover.png").write_bytes((covers / "comic" / "cover5.png").read_bytes())
db.commit()
(data / "history.lua").write_text("return {\n" + "".join(f'{{ ["time"] = {t}, ["file"] = "{p}" }},\n' for t, p in history) + "}\n", encoding="utf-8")
