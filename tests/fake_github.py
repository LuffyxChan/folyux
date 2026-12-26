# A stand-in for GitHub's release pages, over HTTPS on this computer. Usage: fake_github.py FOLDER
# Makes its own certificates in FOLDER and writes the port there. The first part of the path says how to behave.
import hashlib, http.server, json, ssl, subprocess, sys, threading, time
from pathlib import Path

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
            asset = {"name": "folyux-install.tar", "state": "uploaded", "size": len(FILE), "digest": "sha256:" + ("0" * 64 if how == "wrongsum" else SUM),
                     "browser_download_url": ("https://example.org/" if how == "elsewhere" else root) + how + "/file"}
            if how == "nosum": asset["digest"] = None
            if how == "huge": asset["size"] = 10 ** 15
            assets = [] if how == "nofile" else [asset]
            if how in ("small", "othersmall"):
                mine = self.headers["User-Agent"].split("/")[1] if how == "small" else "1.0.0"
                assets.append(dict(asset, name="folyux-update-" + mine + ".tar", size=len(SMALL), digest="sha256:" + hashlib.sha256(SMALL).hexdigest(),
                                   browser_download_url=root + how + "/file"))
            body = "A test.\r\n\r\n**New**\r\n\r\n- One [thing](https://example.org)\r\n- `Two`\r\n\r\n**Update**\r\n\r\nCopy the file."
            release = {"tag_name": "v" + version, "draft": False, "prerelease": how == "early", "body": body, "assets": assets}
            if what == "list":
                if how == "tests": names = ["9.10.0-test2", "9.10.0-test10", "9.9.0", "9.10.0-test1", "9.11.0-beta"]
                elif how == "final": names = ["9.10.0-test2", "9.10.0"]
                else: names = [version]
                release = [dict(release, tag_name="v" + n, prerelease="-" in n) for n in names]
            return self.answer(200, json.dumps(release).encode())
        if what == "file":
            if how == "away": return self.answer(302, b"moved", Location="https://example.org/x")
            if how == "plain": return self.answer(302, b"moved", Location="http://localhost/x")
            if how == "round": return self.answer(302, b"moved", Location=root + "round/file")
            return self.answer(302, b"moved to the real place", Location=root + how + "/bytes")
        if how == "cut":
            self.send_response(200); self.send_header("Content-Length", str(len(FILE))); self.end_headers()
            self.wfile.write(FILE[:3000000]); self.close_connection = True; return
        if how == "changed": return self.answer(200, b"x" + FILE[1:])
        if how == "longer": return self.answer(200, FILE + b"x")
        if how == "slow":
            self.send_response(200); self.send_header("Content-Length", str(len(FILE))); self.end_headers()
            try:
                for i in range(0, len(FILE), 300000): self.wfile.write(FILE[i:i + 300000]); time.sleep(1.2)
            except OSError: pass
            return
        self.answer(200, SMALL if how in ("small", "othersmall") else FILE)

ports = []
for name in "right", "other":
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); context.load_cert_chain(D / (name + ".crt"), D / (name + ".key"))
    server.socket = context.wrap_socket(server.socket, server_side=True, do_handshake_on_connect=False)
    threading.Thread(target=server.serve_forever, daemon=True).start(); ports.append(str(server.server_port))
(D / "ports.part").write_text(" ".join(ports)); (D / "ports.part").rename(D / "ports")
time.sleep(80)
