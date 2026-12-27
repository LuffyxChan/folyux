# A stand-in for GitHub's release pages, over HTTPS on this computer. Usage: fake_github.py FOLDER [ADDON]
# Makes its own certificates in FOLDER and writes the port there. The first part of the path says how to behave.
# ADDON is the add-on's folder: its next versions are made from that. fake_github.py zip HOW VERSION ADDON FILE only writes one.
import functools, hashlib, http.server, io, json, re, ssl, subprocess, sys, threading, time, zipfile
from pathlib import Path

@functools.lru_cache(None)
def addon(how, version, folder):
    """The add-on's zip with another version in it, or with what is wrong when `how` starts with zip."""
    top = "folyux.koplugin/"
    files = {top + p.name: p.read_bytes() for p in sorted(Path(folder).iterdir()) if p.is_file()}
    info, main = top + "folyux_info.lua", top + "main.lua"
    files[info] = re.sub(rb'version = "[^"]*"', b'version = "%s"' % (b"9.9.0" if how == "zipversion" else version.encode()), files[info])
    files[top + "folyux_new.lua"] = b"return true\n"  # so that one can tell which version it is
    mode = {}
    if how == "zipoutside": files["other.koplugin/main.lua"] = b"return {}\n"
    if how == "zipup": files[top + "../../evil.lua"] = b"return {}\n"
    if how == "zipabsolute": files["/tmp/folyux-evil.lua"] = b"return {}\n"
    if how == "zipbackslash": files[top + "x\\..\\..\\evil.lua"] = b"return {}\n"
    if how == "ziplink": files[top + "link.lua"], mode[top + "link.lua"] = b"/etc/passwd", 0o120777
    if how == "zipfile": files = {top[:-1]: b"a file with the folder's name"}
    if how == "zipbig": files[top + "big.bin"] = bytes(6 * 1024 * 1024)
    if how == "zipnomain": del files[main]
    if how == "zipnometa": del files[top + "_meta.lua"]
    if how == "zipnoinfo": del files[info]
    if how == "zipnoaddon": files[info] = files[info].replace(b"addon = true", b"addon = false")
    if how == "zipbroken": files[top + "folyux_ui.lua"] = b"local = 1\n"
    if how == "zipcode": files[info] = b'io.open("folyux-evil", "w"):close()\n' + files[info]
    if how == "zipfails": files[main] = files[main].replace(b"\nreturn Folyux", b'\nerror("made to fail")\nreturn Folyux')
    # These load, and end KOReader while the home screen is built, while it is drawn, a second later, or when a book was opened.
    home = top + "folyux_home.lua"
    if how == "zipcrash": files[home] = files[home].replace(b"function Home.show(ui, tab)", b'function Home.show(ui, tab)\n    error("made to fail")')
    if how == "zippaint": files[home] = files[home].replace(b"\nreturn Home", b'\nfunction Home:paintTo() error("made to fail") end\nreturn Home')
    if how == "zipsoon": files[home] = files[home].replace(b"function Home:onShow()", b'function Home:onShow()\n    UIManager:scheduleIn(1, function() error("made to fail") end)')
    if how == "zipopens": files[main] = files[main].replace(b"function Folyux:onReaderReady()", b'function Folyux:onReaderReady()\n    UIManager:nextTick(function() error("made to fail") end)')
    if how == "zipinit": files[main] = files[main].replace(b"function Folyux:init()", b'function Folyux:init()\n    error("made to fail")')
    if how == "zipnothing": files[main] = b"return nil\n"
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in files.items():
            entry = zipfile.ZipInfo("x"); entry.filename = name
            entry.compress_type, entry.create_system, entry.external_attr = zipfile.ZIP_DEFLATED, 3, mode.get(name, 0o100644) << 16
            z.writestr(entry, data)
    out = out.getvalue()
    if how == "ziptext": return b"this is not a zip " * 1000
    if how == "ziphalf": return out[:len(out) // 2]
    return out

if sys.argv[1] == "zip":
    Path(sys.argv[5]).write_bytes(addon(sys.argv[2], sys.argv[3], sys.argv[4])); sys.exit()
ADDON = sys.argv[2] if len(sys.argv) > 2 else None
def plugin(how, version): return addon(how, version, ADDON) if ADDON else b"only for the add-on" * 1000
D = Path(sys.argv[1]); D.mkdir(parents=True, exist_ok=True)
def run(*a): subprocess.run(a, check=True, cwd=D, stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", "ca.key", "-out", "ca.crt", "-days", "2", "-subj", "/CN=test ca")
for name, host in ("right", "localhost"), ("other", "example.org"):
    run("openssl", "req", "-newkey", "rsa:2048", "-nodes", "-keyout", name + ".key", "-out", name + ".csr", "-subj", "/CN=" + host)
    (D / "ext").write_text("subjectAltName=DNS:" + host)
    run("openssl", "x509", "-req", "-in", name + ".csr", "-CA", "ca.crt", "-CAkey", "ca.key", "-CAcreateserial", "-out", name + ".crt", "-days", "2", "-extfile", "ext")
FILE = b"folyux" * 1000000
SMALL = b"small" * 1000
SUM = hashlib.sha256(FILE).hexdigest()

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def answer(self, code, body=b"", **headers):
        self.send_response(code)
        for k, v in headers.items(): self.send_header(k, v)
        self.send_header("Content-Length", str(len(body))); self.end_headers()
        try: self.wfile.write(body)
        except OSError: pass
    def do_GET(self):
        how, what = self.path.strip("/").split("/")[:2]
        with open(D / "asked", "a") as f: f.write(how + " " + what + " " + self.headers["User-Agent"] + "\n")
        root = "https://localhost:%d/" % self.server.server_port
        if what in ("latest", "list"):
            if how == "busy": return self.answer(403, b"{}")
            if how == "nonsense": return self.answer(200, b"<html>")
            version = {"same": "1.2.0", "older": "1.1.9", "odd": "9.9"}.get(how, "9.10.0")
            def file(name, size, digest, address):
                asset = {"name": name, "state": "uploaded", "size": size, "digest": "sha256:" + ("0" * 64 if how == "wrongsum" else digest),
                         "browser_download_url": ("https://example.org/" if how == "elsewhere" else root) + how + "/" + address}
                if how == "nosum": asset["digest"] = None
                if how == "huge": asset["size"] = 10 ** 15
                return asset
            asset = file("folyux-install.tar", len(FILE), SUM, "file")
            # Each release has a file for the Kindle and one for the add-on. Without its own, the other one must not do.
            def both(version):
                body = plugin(how, version)
                other = file("folyux-koreader-plugin.zip", len(body), hashlib.sha256(body).hexdigest(), "zip-" + version)
                return ([] if how == "nofile" and not ADDON else [asset]) + ([] if how == "nofile" and ADDON else [other])
            assets = []
            if how in ("small", "othersmall"):
                mine = self.headers["User-Agent"].split("/")[1] if how == "small" else "1.0.0"
                assets.append(dict(asset, name="folyux-update-" + mine + ".tar", size=len(SMALL), digest="sha256:" + hashlib.sha256(SMALL).hexdigest(),
                                   browser_download_url=root + how + "/file"))
            body = "A test.\r\n\r\n**New**\r\n\r\n- One [thing](https://example.org)\r\n- `Two`\r\n\r\n**Update**\r\n\r\nCopy the file."
            release = {"tag_name": "v" + version, "draft": False, "prerelease": how == "early", "body": body, "assets": both(version) + assets}
            if what == "list":
                if how == "tests": names = ["9.10.0-test2", "9.10.0-test10", "9.9.0", "9.10.0-test1", "9.11.0-beta"]
                elif how == "final": names = ["9.10.0-test2", "9.10.0"]
                else: names = [version]
                release = [dict(release, tag_name="v" + n, prerelease="-" in n, assets=both(n) + assets) for n in names]
            return self.answer(200, json.dumps(release).encode())
        kind, _, version = what.partition("-")
        if kind in ("file", "zip"):
            if how == "away": return self.answer(302, b"moved", Location="https://example.org/x")
            if how == "plain": return self.answer(302, b"moved", Location="http://localhost/x")
            if how == "round": return self.answer(302, b"moved", Location=root + "round/" + what)
            return self.answer(302, b"moved to the real place", Location=root + how + "/" + ("bytes" if kind == "file" else "zipbytes-" + version))
        whole = plugin(how, version) if kind == "zipbytes" else FILE
        if how == "cut":
            self.send_response(200); self.send_header("Content-Length", str(len(whole))); self.end_headers()
            self.wfile.write(whole[:len(whole) // 2]); self.close_connection = True; return
        if how == "changed": return self.answer(200, b"x" + whole[1:])
        if how == "longer": return self.answer(200, whole + b"x")
        if how == "slow":
            self.send_response(200); self.send_header("Content-Length", str(len(whole))); self.end_headers()
            try:
                for i in range(0, len(whole), len(whole) // 20): self.wfile.write(whole[i:i + len(whole) // 20]); time.sleep(1.2)
            except OSError: pass
            return
        self.answer(200, SMALL if how in ("small", "othersmall") and kind == "bytes" else whole)

ports = []
for name in "right", "other":
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); context.load_cert_chain(D / (name + ".crt"), D / (name + ".key"))
    server.socket = context.wrap_socket(server.socket, server_side=True, do_handshake_on_connect=False)
    threading.Thread(target=server.serve_forever, daemon=True).start(); ports.append(str(server.server_port))
(D / "ports.part").write_text(" ".join(ports)); (D / "ports.part").rename(D / "ports")
time.sleep(110)
