"""Run an actual browser against sibling HTTPS sites on loopback."""
import contextlib
import os

from playwright.sync_api import sync_playwright, expect
from service import PASSWORDS, Sites, SITES, ROOT


def test():
    with contextlib.ExitStack() as stack, sync_playwright() as engine:
        sites = Sites(stack)
        browser = engine.chromium.launch(
            executable_path=os.environ.get("CHROMIUM"),
            args=["--no-proxy-server", "--host-resolver-rules=MAP *.home.test 127.0.0.1"])
        try:
            # The fixture's short-lived self-signed certificate is trusted only
            # inside this disposable context. The Python TLS tests check its SAN.
            context = browser.new_context(ignore_https_errors=True)
            page = context.new_page()
            a, b = SITES
            first, second = ["https://" + sites.host(site) for site in SITES]
            page.goto(first + "/private")
            expect(page).to_have_url(first + "/_auth/login")
            assert not sites.apps[a].calls

            def login(origin, password):
                page.get_by_label("Username").fill("alice")
                page.get_by_label("Password").fill(password)
                page.get_by_role("button", name="Sign in").click()
                expect(page).to_have_url(origin + "/")
                expect(page).to_have_title("Protected")
                assert "spark" not in page.evaluate("document.cookie")

            login(first, PASSWORDS[a])
            assert sites.apps[a].calls[-1][2]["X-App-User"] == "alice"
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
            page.goto(first + "/")
            expect(page).to_have_url(first + "/_auth/login")
            assert page.evaluate("document.cookie") == ""
            print(f"Chromium {browser.version} sign-in, sibling isolation, logout, history and expiry passed")
        finally:
            browser.close()


if __name__ == "__main__":
    test()
