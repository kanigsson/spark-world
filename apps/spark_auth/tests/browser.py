"""Run an actual browser against sibling HTTPS sites on loopback."""
import contextlib
import json
import os
import re
import struct
import subprocess
import zlib

from playwright.sync_api import sync_playwright, expect
from service import NAV, PASSWORDS, Sites, SITES, ROOT


class BrowserSites(Sites):
    def start(self, closed=False):
        # Trust a temporary CA only in Chromium's disposable home. Chromium
        # cannot check installability in incognito or with TLS errors.
        def run(*args):
            subprocess.run(args, cwd=self.dir, stderr=subprocess.DEVNULL, check=True)

        run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
            "-keyout", "ca.key", "-out", "ca.crt", "-subj", "/CN=PWA fixture",
            "-days", "1", "-addext", "basicConstraints=critical,CA:TRUE",
            "-addext", "keyUsage=critical,keyCertSign,cRLSign")
        for path in (".pki/nssdb", ".local/share/pki/nssdb"):
            (self.dir / path).mkdir(parents=True)
            run("certutil", "-N", "-d", "sql:" + path, "--empty-password")
            run("certutil", "-A", "-d", "sql:" + path, "-n", "Test CA",
                "-t", "C,,", "-i", "ca.crt")
        (self.dir / "leaf.conf").write_text(
            "basicConstraints=CA:FALSE\nsubjectAltName=DNS:notes.home.test,DNS:photos.home.test\n"
            "extendedKeyUsage=serverAuth\n")
        run("openssl", "req", "-new", "-key", "key", "-subj", "/CN=notes.home.test", "-out", "req")
        run("openssl", "x509", "-req", "-in", "req", "-CA", "ca.crt", "-CAkey", "ca.key",
            "-CAcreateserial", "-extfile", "leaf.conf", "-out", "cert", "-days", "1")
        self.ctx.load_verify_locations(cafile=str(self.dir / "ca.crt"))
        super().start(closed)


def icon(size):
    def chunk(kind, payload):
        return (struct.pack("!I", len(payload)) + kind + payload
                + struct.pack("!I", zlib.crc32(kind + payload)))

    header = struct.pack("!IIBBBBB", size, size, 8, 2, 0, 0, 0)
    rows = (b"\0" + b"\x88\x44\x11" * size) * size
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def check_manifest(context, origin, backend):
    manifest = dict(name="Notes", start_url="/", display="standalone", icons=[])
    for size in (192, 512):
        path = f"/icon{size}.png"
        backend.assets[path] = "image/png", icon(size)
        manifest["icons"].append(dict(src=path, sizes=f"{size}x{size}", type="image/png"))
    backend.assets["/manifest.webmanifest"] = "application/manifest+json", json.dumps(manifest).encode()
    for credentials, expected in [("", 401), ('crossorigin="use-credentials"', 200)]:
        backend.assets["/install"] = "text/html", (
            f'<link rel="manifest" href="/manifest.webmanifest" {credentials}>').encode()
        page = context.new_page()
        cdp = context.new_cdp_session(page)
        cdp.send("Page.enable")
        with page.expect_response("**/manifest.webmanifest") as response:
            page.goto(origin + "/install")
            cdp.send("Page.getAppManifest")
        assert response.value.status == expected
        if credentials:
            errors = cdp.send("Page.getInstallabilityErrors")["installabilityErrors"]
            assert not errors, errors
            assert any(path.startswith("/icon") and h["X-App-User"] == "alice"
                       and "Cookie" not in h for _, path, h, _ in backend.calls)
        page.close()


def launch(engine, directory):
    return engine.chromium.launch_persistent_context(
        user_data_dir=directory / "profile", executable_path=os.environ.get("CHROMIUM"),
        env=dict(os.environ, HOME=str(directory), XDG_DATA_HOME=str(directory / ".local/share"),
                 XDG_CONFIG_HOME=str(directory / ".config")),
        args=["--no-proxy-server", "--host-resolver-rules=MAP *.home.test 127.0.0.1"])


def test():
    with contextlib.ExitStack() as stack, sync_playwright() as engine:
        sites = BrowserSites(stack)
        context = launch(engine, sites.dir)
        try:
            page = context.new_page()
            a, b = SITES
            first, second = ["https://" + sites.host(site) for site in SITES]
            page.goto(first + "/private?ignore=secret")
            expect(page).to_have_url(re.compile(re.escape(first) + r"/_auth/login\?request=[0-9a-f]{64}$"))
            assert not sites.apps[a].calls

            def login(origin, password, target="/"):
                page.get_by_label("Username").fill("alice")
                page.get_by_label("Password").fill(password)
                page.get_by_role("button", name="Sign in").click()
                expect(page).to_have_url(origin + target)
                expect(page).to_have_title("Protected")
                assert "spark" not in page.evaluate("document.cookie")

            login(first, PASSWORDS[a], "/private")
            assert sites.apps[a].calls[-1][2]["X-App-User"] == "alice"
            check_manifest(context, first, sites.apps[a])
            page.goto(second + "/")
            expect(page).to_have_url(second + "/_auth/login")
            assert not sites.apps[b].calls
            login(second, PASSWORDS[b])
            cookies = [c for c in context.cookies() if c["name"] == "__Host-spark"]
            assert len(cookies) == 2 and cookies[0]["value"] != cookies[1]["value"]
            assert all(c["httpOnly"] and c["secure"] and c["sameSite"] == "Lax"
                       and not c["domain"].startswith(".") for c in cookies)
            calls = len(sites.apps[a].calls)
            # A same-site cross-origin simple POST needs no CORS preflight.
            page.evaluate("""async url => {
                await fetch(url, {method:'POST', credentials:'include',
                                  mode:'no-cors', body:'change'});
            }""", first + "/change")
            assert len(sites.apps[a].calls) == calls
            assert page.evaluate("""async () => (await fetch('/change',
                {method:'POST',body:'ok'})).status""") == 200
            assert sites.apps[b].calls[-1][-1] == b"ok"
            page.goto(first + "/")
            page.goto(first + "/_auth/logout")
            page.get_by_role("button", name="Sign out").click()
            expect(page).to_have_url(first + "/_auth/login")
            assert not any(c["name"] == "__Host-spark" for c in context.cookies(first))
            page.go_back()
            page.go_back()
            expect(page.locator("body")).not_to_contain_text("private content")
            page.goto(first + "/")
            expect(page).to_have_url(first + "/_auth/login")
            page.goto(second + "/")
            expect(page).to_have_title("Protected")
            clock = sites.dir / "clock"
            clock.write_text("100")
            sites.restart(a, ROOT / "bin/clock_test", TEST_CLOCK=str(clock))
            page.goto(first + "/")
            login(first, PASSWORDS[a])
            count = len(sites.apps[a].calls)
            clock.write_text("-1")
            assert sites.request(a, headers={"Sec-Fetch-Site": "same-origin"})[0] == 502
            assert len(sites.apps[a].calls) == count
            clock.write_text("1900")
            assert page.evaluate("""async () => {
                const r = await fetch('/api');
                return [r.status, r.headers.get('X-Spark-Login')];
            }""") == [401, "/_auth/login"]
            assert len(sites.apps[a].calls) == count
            page.goto(first + "/")
            expect(page).to_have_url(first + "/_auth/login")
            assert page.evaluate("document.cookie") == ""
            # Stale handles fall back to root even when a new form is valid.
            stale = sites.request(a, path="/reader", headers=NAV)[1]["Location"]
            assert "?request=" in stale
            clock.write_text("2200")
            page.goto(first + stale)
            login(first, PASSWORDS[a])
            clock.write_text("1900")
            sites.ctl(a, "policy", "--idle-ttl", "86400", "--abs-ttl", "604800", "--persistent")
            sites.restart(a, ROOT / "bin/clock_test", TEST_CLOCK=str(clock))
            page.goto(first + "/")
            login(first, PASSWORDS[a])
            context.close()
            context = launch(engine, sites.dir)
            page = context.new_page()
            clock.write_text(str(1900 + 86399))
            page.goto(first + "/")
            expect(page).to_have_title("Protected")
            clock.write_text(str(1900 + 86399 + 86400))
            page.goto(first + "/")
            expect(page).to_have_url(first + "/_auth/login")
            print(f"Chromium {context.browser.version} manifest, deep links, sign-in, sibling isolation, logout, history, persistence and expiry passed")
        finally:
            context.close()


if __name__ == "__main__":
    test()
