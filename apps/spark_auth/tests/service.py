"""Exercise the release binaries and bundled routes with ephemeral accounts."""
import contextlib
import http.client
import os
import socket
import re
import stat
import subprocess
import time
from urllib.parse import urlencode

from proxy import Edge, ROOT, SITES, stop

DAEMON = ROOT / "bin/spark_auth"
CTL = ROOT / "bin/spark-authctl"
PASSWORDS = {"notes": "notes-pässword #+&/=", "photos": "another!secret!for!photos"}
NAV = {"Sec-Fetch-Site": "none", "Sec-Fetch-Mode": "navigate", "Sec-Fetch-Dest": "document"}
SAME = {"Sec-Fetch-Site": "same-origin"}


class Sites(Edge):
    def __init__(self, stack):
        super().__init__(stack)
        self.services = {}
        self.events = self.dir / "events"
        for site in SITES:
            (self.dir / site).chmod(0o700)
            self.ctl(site, "init", self.host(site))
            self.ctl(site, "add-user", "alice", password=PASSWORDS[site])
            self.restart(site)

    def ctl(self, *args, password="", succeeds=True):
        res = subprocess.run([CTL, "--offline", self.dir, *args], input=password.encode(),
                             capture_output=True)
        assert (res.returncode == 0) == succeeds, (args, res.stderr)
        assert "$argon2" not in res.stdout.decode()

    def restart(self, site, binary=DAEMON, **extra):
        if site in self.services:
            stop(self.services[site])
        directory = self.dir / site
        for name in ("ui.sock", "verify.sock"):
            (directory / name).unlink(missing_ok=True)
        proc = subprocess.Popen([binary, site, self.dir / (site + ".conf"), directory],
                                env=dict(os.environ, **extra),
                                stderr=self.stack.enter_context(self.events.open("ab")))
        self.stack.callback(stop, proc)
        self.services[site] = proc
        for _ in range(100):
            if proc.poll() is not None:
                raise RuntimeError(self.events.read_text())
            if (directory / "ui.sock").exists():
                for name in ("ui.sock", "verify.sock"):
                    assert stat.S_IMODE((directory / name).stat().st_mode) == 0o770
                return
            time.sleep(.02)
        raise TimeoutError

    def form(self, site, action="login", session="", location=None):
        path = "/_auth/" + action
        status, headers, html = self.request(site, path=location or path, headers=NAV)
        assert status == 200, (status, self.events.read_text())
        assert f'action="{path}"'.encode() in html
        csrf = re.search(rb'name=csrf value="([0-9a-f]{64})"', html)[1].decode()
        cookie = headers["Set-Cookie"].split(";")[0]
        assert cookie == "__Host-spark-form=" + csrf
        hdr = {**SAME, "Origin": "https://" + self.host(site),
               "Content-Type": "application/x-www-form-urlencoded",
               "Cookie": cookie + ("; " + session if session else "")}
        return path, hdr, csrf

    def login(self, site, password=None, user="alice", expected=303, session="", max_age=None):
        path, hdr, csrf = self.form(site, session=session)
        data = urlencode(dict(csrf=csrf, user=user, password=password or PASSWORDS[site]))
        status, fields, _ = self.request(site, "POST", path, data, hdr)
        assert status == expected, (status, expected, self.events.read_text())
        if expected == 303:
            assert fields["Location"] == "/"
            cookie = fields["Set-Cookie"]
            for attr in ["Secure", "HttpOnly", "SameSite=Lax", "Path=/"]:
                assert attr in cookie
            assert "Domain" not in cookie
            assert [v for v in cookie.split("; ") if v.startswith("Max-Age=")] == (
                [] if max_age is None else [f"Max-Age={max_age}"])
            return cookie.split(";")[0]
        assert "Set-Cookie" not in fields and "X-Spark-Login" not in fields

    def verify_socket(self, site, fields):
        conn = http.client.HTTPConnection("localhost", timeout=3)
        conn.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        conn.sock.settimeout(3)
        conn.sock.connect(str(self.dir / site / "verify.sock"))
        try:
            conn.putrequest("GET", "/verify", skip_host=True)
            conn.putheader("Host", self.host(site))
            conn.putheader("Sec-Fetch-Site", "same-origin")
            conn.putheader("X-Spark-Method", "GET")
            for name, val in fields:
                conn.putheader(name, val)
            conn.endheaders()
            response = conn.getresponse()
            response.read()
            return response.status
        finally:
            conn.close()

    def private(self, site, cookie):
        return self.request(site, headers={**SAME, "Cookie": cookie})[0]


def check_returns(s, a, b):
    def destination(path):
        status, fields, _ = s.request(a, path=path, headers={**NAV, "X-Spark-Path": "/fake"})
        assert status == 303, (path, status)
        return fields["Location"]

    for path in ["/", "/a//b", "/a/../b", "/%2Fhost", "/a%0Db", "/name@host",
                 "/x%20y", "/a%5Cb", "/" + "x" * 1024]:
        assert destination(path) == "/_auth/login", path
    first = destination("/reader/19?private=SECRET_QUERY")
    longest = "/" + "x" * 1023
    second = destination(longest)
    assert first != second
    for location in (first, second):
        assert re.fullmatch(r"/_auth/login[?]request=[0-9a-f]{64}", location), location
    for path in ["/_auth/login?next=https://elsewhere", first + "&" + second.split("?")[1],
                 first.replace("login", "logout")]:
        assert s.request(a, path=path, headers=NAV)[0] == 400

    # A handle from a different instance carries no destination. Consume
    # both local handles before either form is posted, then post in reverse.
    forms = [(site, target, s.form(site, location=location)) for site, location, target in
             [(b, first, "/"), (a, first, "/reader/19"), (a, second, longest), (a, first, "/")]]
    for site, target, (path, hdr, csrf) in reversed(forms):
        data = urlencode(dict(csrf=csrf, user="alice", password=PASSWORDS[site]))
        assert s.request(site, "POST", first, data, hdr)[0] == 400
        status, fields, _ = s.request(site, "POST", path, data, hdr)
        assert status == 303 and fields["Location"] == target, (status, fields["Location"])
        assert s.request(site, "POST", path, data, hdr)[0] == 403
    assert not s.apps[a].calls and not s.apps[b].calls
    s.restart(a)
    s.restart(b)


def test():
    with contextlib.ExitStack() as stack:
        s = Sites(stack)
        a, b = SITES
        subprocess.run([ROOT / "deploy/check-edge", s.host(a), "127.0.0.1"],
                       env=dict(os.environ, CURL_CA_BUNDLE=str(s.dir / "cert")), check=True)
        check_returns(s, a, b)
        s.ctl(a, "add-user", "alice", succeeds=False)
        s.ctl(a, "add-user", "bob", password="short", succeeds=False)
        s.ctl(a, "list")
        config = s.dir / "notes.conf"
        assert stat.S_IMODE(config.stat().st_mode) == 0o600
        good = config.read_bytes()
        for invalid in ("idle_ttl=0", "idle_ttl=-1", "abs_ttl=100", "idle_ttl=2_000",
                        "idle_ttl=604801 abs_ttl=2592000", "abs_ttl=2592001",
                        "persistent=yes", "idle_ttl=1 idle_ttl=2", "abs_ttl", "other=1"):
            bad = s.dir / "bad"
            bad.write_bytes(good.replace(b"\n", b" " + invalid.encode() + b"\n", 1))
            assert subprocess.run([DAEMON, a, bad, "--check"], capture_output=True).returncode, invalid
        s.ctl(a, "policy", "--idle-ttl", "36000", succeeds=False)
        s.ctl(a, "policy", "--abs-ttl", "600 persistent=true", succeeds=False)
        assert config.read_bytes() == good
        s.ctl(a, "policy", "--idle-ttl", "604800", "--abs-ttl", "2592000")
        s.ctl(a, "policy", "--persistent")
        s.ctl(a, "add-user", "temporary", password=PASSWORDS[b])
        s.ctl(a, "disable-user", "temporary")
        s.restart(a)
        saved = s.login(a, max_age=2592000)
        assert s.private(a, saved) == 200
        s.ctl(a, "policy", "--reset")
        assert config.read_bytes() == good
        s.restart(a)
        assert s.private(a, saved) == 401
        s.apps[a].calls.clear()
        for content in [b"", good.replace(b"m=65536", b"m=99999"),
                        good + good.splitlines(keepends=True)[1],
                        good.replace(b"alice", b"ALICE"), good[:-2], b"x" * 4097,
                        good.replace(b"notes ", b"photos ")]:
            bad = s.dir / "bad"
            bad.write_bytes(content)
            assert subprocess.run([DAEMON, a, bad, "--check"], capture_output=True).returncode
        assert s.request(a, headers=NAV)[0] == 303
        status, headers, _ = s.request(a, headers=SAME)
        assert status == 401 and headers.get_all("X-Spark-Login") == ["/_auth/login"]
        for path in ["/", "/_auth/login"]:
            status, fields, body = s.request(a, path=path)
            assert status == 403 and b"Sec-Fetch-Site" in body and "X-Spark-Login" not in fields
        assert b"Sec-Fetch-Mode" in s.request(a, path="/_auth/login", headers=SAME)[2]
        status, _, body = s.request(a, "POST", headers={**SAME, "Origin":"null"})
        assert status == 403 and b"invalid Origin" in body
        status, _, body = s.request(a, headers={**SAME, "Cookie":"__Host-spark=bad"})
        assert status == 403 and b"Invalid session cookie" in body
        assert s.request(a, "POST", headers={**SAME, "Origin": "https://" + s.host(a)})[0] == 401
        for origin in ["null", "", "https://" + s.host(b)]:
            path, hdr, csrf = s.form(a)
            hdr["Origin"] = origin
            assert s.request(a, "POST", path, "csrf=" + csrf, hdr)[0] in (400, 403)
        path, hdr, csrf = s.form(a)
        for payload in ["csrf=" + csrf + "&user=a&password=%ZZ", "csrf=" + csrf * 2,
                        "csrf=" + csrf + "&user=a&password=x&password=y"]:
            assert s.request(a, "POST", path, payload, hdr)[0] == 403
        assert s.request(a, "POST", path, "x" * 4097, hdr)[0] == 413
        assert s.private(a, "x=" + "x" * 8192) == 400
        s.login(a, PASSWORDS[b], expected=401)
        s.login(a, user="unknown", expected=401)
        one = s.login(a)
        fields = [("Cookie", one), ("X-Spark-App", a)]
        assert s.verify_socket(a, fields) == 204
        assert s.verify_socket(a, fields + [("Cookie", one)]) == 403
        assert s.verify_socket(a, fields + [("Cookie", "unrelated=1")]) == 204
        assert s.verify_socket(a, fields + [("X-Spark-App", a)]) == 400
        assert s.verify_socket(a, [("Cookie", one), ("X-Spark-App", b)]) == 403
        assert s.verify_socket(a, fields + [("Origin", "null"), ("Origin", "null")]) == 400
        assert s.private(b, one) == 401
        assert s.private(a, one + "; " + one) == 403
        assert s.private(a, "__Host-spark=" + "A" * 64) == 403
        assert not s.apps[a].calls and not s.apps[b].calls
        assert s.private(a, one) == 200
        assert s.apps[a].calls.pop()[2]["X-App-User"] == "alice"
        two = s.login(a, session=one)
        assert two != one and s.private(a, one) == 401
        path, hdr, csrf = s.form(a, "logout", two)
        assert s.request(a, "POST", path, "csrf=" + csrf, hdr)[0] == 303
        assert s.request(a, "POST", path, "csrf=" + csrf, hdr)[0] == 403
        assert s.private(a, two) == 401
        three = s.login(a)
        s.services[a].kill()
        s.services[a].wait()
        assert s.private(a, three) == 502
        s.restart(a)
        assert s.private(a, three) == 401
        s.ctl(a, "add-user", "bob", password="another-password-for-bob")
        s.ctl(a, "disable-user", "alice")
        s.restart(a)
        s.login(a, expected=401)
        bob = s.login(a, user="bob", password="another-password-for-bob")
        assert s.private(a, bob) == 200
        assert s.apps[a].calls.pop()[2]["X-App-User"] == "bob"
        s.ctl(a, "change-password", "bob", password="changed-password-for-bob")
        s.restart(a)
        assert s.private(a, bob) == 401
        s.login(a, user="bob", password="another-password-for-bob", expected=401)
        s.login(a, user="bob", password="changed-password-for-bob")
        stop(s.proc)
        s.start(closed=True)
        assert s.private(a, bob) == 503 and not s.apps[a].calls
        logs = s.log.read_text() + s.events.read_text()
        for secret in [one, two, csrf, bob, PASSWORDS[b], "$argon2", "another-password-for-bob"]:
            assert secret not in logs
        print("Real account, isolation, revocation, failure and closed rollback checks passed")


if __name__ == "__main__":
    test()
