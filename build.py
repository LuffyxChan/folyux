#!/usr/bin/env python3
"""Builds Folyux from official releases plus our patches and plugins.

  python3 build.py kindle [--userdata DIR]   -> dist/folyux-install.tar and dist/FolyuxReader.sh
  python3 build.py linux                     -> an unpacked copy for testing on a PC

Downloads are read from --downloads and must match the checksums in config.json.
Every patch must apply exactly, otherwise the build stops.
"""
import base64
import argparse, hashlib, io, json, os, re, shutil, sqlite3, subprocess, sys, tarfile, tempfile, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CFG = json.loads((ROOT / "config.json").read_text(encoding="utf-8"))
EPOCH = 1798156800  # fixed file dates, so that two builds are identical


def fail(msg):
    sys.exit(f"BUILD STOPPED: {msg}")


def checked(downloads, entry):
    hits = sorted(downloads.rglob(entry["file"]))
    if not hits:
        fail(f"{entry['file']} is missing from {downloads}")
    want = entry.get("sha256") or fail(f"no checksum in config.json for {entry['file']}")
    got = hashlib.sha256(hits[0].read_bytes()).hexdigest()
    if got != want:
        fail(f"{hits[0]} has checksum {got}, expected {want}")
    return hits[0]


def unzip(archive, dest, top):
    """Extracts only the folder `top`, stripped of its name. Returns the paths that were executable."""
    executable = set()
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            parts = Path(info.filename).parts
            if ".." in parts or info.filename.startswith("/"):
                fail(f"unsafe path in {archive.name}: {info.filename}")
            if len(parts) < 2 or parts[0] != top or info.is_dir():
                continue
            out = dest.joinpath(*parts[1:])
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(z.read(info))
            if (info.external_attr >> 16) & 0o111:
                out.chmod(0o755)
                executable.add(out)
    if not any(dest.iterdir()):
        fail(f"{archive.name} has no folder {top}")
    return executable


def patch(tree, folder):
    for p in sorted((ROOT / "patches" / folder).glob("*.patch")):
        # No fuzz: a patch that no longer fits must be looked at by a person.
        r = subprocess.run(["patch", "-p1", "--fuzz=0", "--no-backup-if-mismatch", "--batch", "--forward", "-i", str(p)],
                           cwd=tree, capture_output=True, text=True)
        if r.returncode:
            fail(f"{folder}/{p.name} does not apply:\n{r.stdout}{r.stderr}")
        print(f"  patched {folder}: {p.name}")


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def assemble(app, downloads, target):
    if target == "kindle":
        unzip(checked(downloads, CFG["koreader"]["kindlehf"]), app, "koreader")
    else:
        with tarfile.open(checked(downloads, CFG["koreader"]["linux"])) as t, tempfile.TemporaryDirectory() as tmp:
            t.extractall(tmp, filter="tar")
            shutil.copytree(Path(tmp) / "lib/koreader", app, dirs_exist_ok=True, symlinks=True)
    patch(app, "koreader")

    credits = [f"KOReader {CFG['koreader']['version']} (AGPL-3.0)"]
    notice = [f"{CFG['name']} {CFG['version']}: an unofficial build. Unmodified sources are at the links below;",
              "the changes are the patch files of this project.", "",
              f"KOReader {CFG['koreader']['version']}, AGPL-3.0, https://github.com/koreader/koreader"]
    for name, entry in CFG["plugins"].items():
        dest = app / "plugins" / f"{name}.koplugin"
        dest.mkdir()
        unzip(checked(downloads, entry), dest, f"{name}.koplugin")
        patch(dest, name)
        credits.append(f"{name} {entry['version']} ({entry['license']})")
        notice.append(f"{name} {entry['version']}, {entry['license']}, {entry['source']}")
    for own in sorted((ROOT / "plugins").glob("*.koplugin")):
        shutil.copytree(own, app / "plugins" / own.name)

    shutil.copy(ROOT / "resources/logo.png", app / "resources/koreader.png")  # shown where there is no other picture

    (app / "frontend/folyux_info.lua").write_text(
        "-- Written by build.py from config.json.\nreturn {\n"
        + "".join(f"    {k} = {lua_str(v)},\n" for k, v in
                  (("name", CFG["name"]), ("id", CFG["id"]), ("version", CFG["version"]),
                   ("tagline", CFG["tagline"]), ("repo", CFG["repo"]), ("credits", "\n".join(credits))))
        + "}\n", encoding="utf-8")
    (app / "NOTICE-FOLYUX.txt").write_text("\n".join(notice) + "\n", encoding="utf-8")


def seed(app, userdata):
    """Settings carried over from KOReader. The launcher puts them in place on first start only."""
    dest = app / "first-run-data"
    (dest / "settings").mkdir(parents=True)
    text = (userdata / "settings.reader.lua").read_text(encoding="utf-8")
    # Would reopen a manga chapter from KOReader's own download folder.
    text = re.sub(r'^\s*\["lastfile"\] = "/mnt/us/koreader/.*\n', "", text, flags=re.M)
    (dest / "settings.reader.lua").write_text(text, encoding="utf-8")
    for n in ("defaults.custom.lua", "history.lua"):
        if (userdata / n).exists():
            shutil.copy(userdata / n, dest / n)
    for f in sorted((userdata / "settings").iterdir()):
        if f.is_file() and not f.name.endswith(".old"):
            shutil.copy(f, dest / "settings" / f.name)
    rk = userdata / "rakuyomi"
    if rk.exists():
        shutil.copytree(rk, dest / "rakuyomi", ignore=shutil.ignore_patterns("downloads", "*-shm"))
        db = sqlite3.connect(dest / "rakuyomi/database.db")  # folds the pending journal into the database
        db.execute("pragma wal_checkpoint(truncate)")
        if db.execute("pragma integrity_check").fetchone()[0] != "ok":
            fail("the copied manga library is damaged")
        db.close()
        for extra in (dest / "rakuyomi").glob("database.db-*"):
            extra.unlink()


def package(app, out):
    top = CFG["id"]
    index = app / "ota/package.index"
    index.parent.mkdir(exist_ok=True)
    (app / "install-complete").write_text(CFG["version"] + "\n")
    names = sorted(p.relative_to(app).as_posix() for p in app.rglob("*") if p.is_file())
    # Personal files stay out of this list: the launcher deletes listed files that a newer version drops.
    program = [n for n in names if not n.startswith("first-run-data/")]
    index.write_text("".join(f"{top}/{n}\n" for n in sorted(set(program) | {"ota/package.index"})), encoding="utf-8")
    names = sorted(set(names) | {"ota/package.index"})
    names.remove("install-complete")
    names.append("install-complete")  # last, so that it only exists once everything else does
    with tarfile.open(out, "w", format=tarfile.GNU_FORMAT) as t:
        for n in names:
            data = (app / n).read_bytes()
            info = tarfile.TarInfo(f"{top}/{n}")
            info.size, info.mtime = len(data), EPOCH
            info.mode = 0o755 if os.access(app / n, os.X_OK) else 0o644
            t.addfile(info, io.BytesIO(data))
    return len(names)


def small(old, new, out):
    """An update with only the files that differ between two install files. The launcher installs it like a whole one."""
    def read(path):
        with tarfile.open(path) as t:
            return {m.name: (m.mode, t.extractfile(m).read()) for m in t if m.isfile()}
    top = CFG["id"]
    before, after = read(old), read(new)
    done, index = f"{top}/install-complete", f"{top}/ota/package.index"
    version = before[done][1].decode().strip()
    names = [n for n in sorted(after) if n in (done, index) or n not in before or before[n][1] != after[n][1]]
    names.remove(done)
    names.append(done)  # last, as in a whole install file
    out.mkdir(parents=True, exist_ok=True)
    path = out / f"{top}-update-{version}.tar"
    with tarfile.open(path, "w", format=tarfile.GNU_FORMAT) as t:
        for n in names:
            info = tarfile.TarInfo(n)
            info.mode, info.size, info.mtime = after[n][0], len(after[n][1]), EPOCH
            t.addfile(info, io.BytesIO(after[n][1]))
    print(f"  {path.name}: from {version} to {after[done][1].decode().strip()}, {len(names)} files, {path.stat().st_size / 1e3:.0f} KB")


def main():
    a = argparse.ArgumentParser()
    a.add_argument("target", choices=("kindle", "linux", "small"))
    a.add_argument("--old", type=Path, help="small: the install file of the version to update from")
    a.add_argument("--new", type=Path, help="small: the install file of the new version")
    a.add_argument("--downloads", type=Path, default=ROOT / "downloads")
    a.add_argument("--out", type=Path, default=ROOT / "dist")
    a.add_argument("--userdata", type=Path)
    a = a.parse_args()
    if a.target == "small":
        if not a.old or not a.new:
            fail("small needs --old and --new")
        return small(a.old, a.new, a.out)
    print(f"{CFG['name']} {CFG['version']} for {a.target}")
    with tempfile.TemporaryDirectory() as tmp:
        app = Path(tmp) / CFG["id"]
        app.mkdir()
        assemble(app, a.downloads, a.target)
        if a.target == "linux":
            if a.out.exists():
                if not (a.out / "frontend/folyux_info.lua").exists():
                    fail(f"{a.out} exists and is not a {CFG['name']} build")
                shutil.rmtree(a.out)
            shutil.copytree(app, a.out, symlinks=True)
            print(f"  ready: {a.out}")
            return
        if a.userdata:
            seed(app, a.userdata)
        a.out.mkdir(parents=True, exist_ok=True)
        tar = a.out / f"{CFG['id']}-install.tar"
        count = package(app, tar)
        launcher = (ROOT / "launcher/launcher.sh.in").read_text(encoding="utf-8")
        launcher = launcher.replace("@ICON@", base64.b64encode((ROOT / "resources/entry.png").read_bytes()).decode()).replace("@NAME@", CFG["name"]).replace("@ID@", CFG["id"])
        (a.out / f"{CFG['name']}Reader.sh").write_text(launcher, encoding="utf-8", newline="\n")
        print(f"  {tar.name}: {count} files, {tar.stat().st_size / 1e6:.1f} MB, sha256 {hashlib.sha256(tar.read_bytes()).hexdigest()}")


main()
