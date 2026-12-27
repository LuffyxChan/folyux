#!/usr/bin/env python3
"""The art for the README pictures: public-domain images listed in art.txt, checked and saved to DOWNLOADS/art.
fetch_art.py [--downloads DIR]"""
import argparse, hashlib, sys, time, urllib.request
from pathlib import Path

here = Path(__file__).resolve().parent
a = argparse.ArgumentParser()
a.add_argument("--downloads", type=Path, default=here.parents[1] / "downloads")
folder = a.parse_args().downloads / "art"
folder.mkdir(parents=True, exist_ok=True)
for line in (here / "art.txt").read_text(encoding="utf-8").splitlines():
    if not line or line.startswith("#"): continue
    url, sha, number = line.split("\t")[:3]
    path = folder / f"{number}.jpg"
    if not path.exists():
        time.sleep(1)  # the museum turns away quick callers
        data = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=120).read()
        if hashlib.sha256(data).hexdigest() != sha: sys.exit(f"wrong checksum: {url}")
        path.write_bytes(data)
    elif hashlib.sha256(path.read_bytes()).hexdigest() != sha:
        sys.exit(f"wrong checksum: {path}")
print(f"art is in {folder}")
