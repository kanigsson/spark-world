"""A real TLS edge and two private recording backends. No host changes."""
import contextlib
import http.client
import http.server
import os
from pathlib import Path
import socket
import socketserver
import ssl
import subprocess
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
SITES = ("notes", "photos")


class Recorder(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        self.server.calls.append((self.command, self.path, self.headers, body))
        status, fields = self.server.reply
        content = b"<title>Protected</title>private content"
        if self.path in self.server.assets:
            mime, content = self.server.assets[self.path]
            fields = {**fields, "Content-Type": mime}
        self.send_response(status)
        for name, value in fields.items():
            self.send_header(name, value)
        self.end_headers()
        if status == 200:
            self.wfile.write(content)

    do_POST = do_GET

    def log_message(self, *args):
        pass


def listen(stack, path):
    server = stack.enter_context(socketserver.UnixStreamServer(str(path), Recorder))
    server.calls = []
    server.assets = {}
    server.reply = 200, {"Content-Type": "text/html", "Set-Cookie": "bad=1", "Access-Control-Allow-Origin": "*"}
    threading.Thread(target=server.serve_forever, args=(0.02,), daemon=True).start()
    stack.callback(server.shutdown)
    return server


def stop(process):
    process.terminate()
    process.wait(timeout=5)


class Edge:
    def __init__(self, stack):
        self.stack = stack
        self.dir = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            self.port = sock.getsockname()[1]
        self.apps = {}
        for site in SITES:
            (self.dir / site).mkdir()
            self.apps[site] = listen(stack, self.dir / site / "app.sock")
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
                        "-keyout", "key", "-out", "cert", "-days", "1",
                        "-subj", "/CN=notes.home.test", "-addext",
                        "subjectAltName=DNS:notes.home.test,DNS:photos.home.test"],
                       cwd=self.dir, check=True, stderr=subprocess.DEVNULL)
        self.ctx = ssl.create_default_context(cafile=str(self.dir / "cert"))
        self.log = self.dir / "caddy.log"
        self.start()

    def host(self, site):
        return f"{site}.home.test:{self.port}"

    def start(self, closed=False):
        config = (ROOT / "deploy/global.caddy").read_text().replace(
            "admin off", "admin off\n\tauto_https off")
        config += f"import {ROOT}/deploy/protected.caddy\n"
        for site in SITES:
            path = self.dir / site
            route = ("respond 503" if closed else
                     f"import spark_protected {site} {path} {path}/app.sock")
            config += (f"https://{self.host(site)} {{\n\tbind 127.0.0.1\n"
                       f"\ttls cert key\n\t{route}\n}}\n")
        (self.dir / "Caddyfile").write_text(config)
        self.proc = subprocess.Popen(
            ["caddy", "run", "--config", "Caddyfile"], cwd=self.dir,
            env=dict(os.environ, XDG_DATA_HOME=str(self.dir), XDG_CONFIG_HOME=str(self.dir)),
            stderr=self.stack.enter_context(self.log.open("ab")))
        self.stack.callback(stop, self.proc)
        for _ in range(100):
            if self.proc.poll() is not None:
                break
            try:
                with socket.create_connection(("127.0.0.1", self.port)):
                    return
            except OSError:
                time.sleep(0.03)
        raise RuntimeError(self.log.read_text())

    def request(self, site, method="GET", path="/", body=None, headers=None):
        conn = http.client.HTTPSConnection(site + ".home.test", self.port,
                                           timeout=10, context=self.ctx)
        conn.sock = self.ctx.wrap_socket(socket.create_connection(
            ("127.0.0.1", self.port), timeout=10), server_hostname=site + ".home.test")
        try:
            conn.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            conn.request(method, path, body, headers or {})
            res = conn.getresponse()
            return res.status, res.headers, res.read()
        finally:
            conn.close()


def test():
    with contextlib.ExitStack() as stack:
        edge = Edge(stack)
        for site, app in edge.apps.items():
            auth = listen(stack, edge.dir / site / "verify.sock")
            user = {"X-Spark-User": "alice"}
            allow = {"X-Spark-Decision": "allow", **user}
            for code, fields, expected in [
                (204, user, 502), (204, {"X-Spark-Decision": "allow"}, 502),
                (204, {**allow, "X-Spark-User": "bad:name"}, 502),
                (200, allow, 502), (500, {}, 502), (401, {}, 401), (403, {}, 403),
                (429, {}, 429), (303, {"Location": "/_auth/login"}, 303),
            ]:
                auth.reply = code, fields
                result, h, _ = edge.request(site)
                assert result == expected and not app.calls, (result, code, fields)
                if result == 303:
                    assert h["Location"] == "/_auth/login"
            auth.reply = 204, allow
            for key in ["Upgrade", "X-HTTP-Method-Override"]:
                assert edge.request(site, headers={key: "x"})[0] == 403
            assert edge.request(site, path="/_auth/verify")[0] == 404
            status, h, _ = edge.request(site, "POST", "/save?x=1", "data", {
                "X-App-User": "fake", "X_App-User": "fake", "Authorization": "secret",
                "Remote-User": "fake", "Cookie": "test=1", "X-Spark-App": "other",
                "X-Spark-Path": "/fake", "X-Spark-Method": "GET", "Connection": "X-App-User"})
            assert status == 200 and len(app.calls) == 1, (status, edge.log.read_text())
            assert "Set-Cookie" not in h and "Access-Control-Allow-Origin" not in h
            method, path, headers, data = app.calls.pop()
            assert (method, path, data) == ("POST", "/save?x=1", b"data")
            assert headers.get_all("X-App-User") == ["alice"], headers
            for field in ["X_App-User", "Authorization", "Remote-User", "Cookie", "X-Spark-App", "X-Spark-Path"]:
                assert field not in headers, field
            method, path, headers, data = auth.calls[-1]
            assert (method, path, data) == ("GET", "/verify", b"")
            assert headers["X-Spark-Method"] == "POST" and headers["X-Spark-App"] == site
            assert headers.get_all("X-Spark-Path") == ["/save"], headers
            auth.reply = 401, {}
            assert edge.request(site, path="/a%2Fb?ignore")[0] == 401
            assert auth.calls[-1][2]["X-Spark-Path"] == "/a%2Fb", auth.calls[-1]
            auth.reply = 204, allow
            app.reply = 401, {"X-Spark-Login": "/_auth/login"}
            status, h, _ = edge.request(site)
            assert status == 401 and "X-Spark-Login" not in h
            assert len(app.calls) == 1
            app.calls.clear()
            auth.shutdown()
            auth.server_close()
            assert edge.request(site, path="/?SECRET_QUERY", headers={
                "Cookie": "SECRET_COOKIE", "X-Secret": "SECRET_HEADER"})[0] == 502
            assert not app.calls and "SECRET_" not in edge.log.read_text()
        print("Proxy checks passed on two TLS hosts")


if __name__ == "__main__":
    test()
