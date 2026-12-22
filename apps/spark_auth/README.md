# spark_auth v2

One Linux service per HTTPS site. Caddy keeps the application private until
the service validates a browser session. Each site owns its own username and
password list. The same username on two sites has no shared privileges.

**Installing the binary release?** Start with [the deployment runbook](DEPLOY.md).
The archive includes the daemon, account utility, Caddy and systemd files,
and server tests. It requires compatible Linux libraries and Caddy. The
source build and proof steps below are for the build machine.

**Already running v1?** Follow the [upgrade and rollback steps](DEPLOY.md#8-shutdown-backup-and-upgrade)
before [adding a second site](DEPLOY.md#9-add-a-second-site). Keep the
first site's account file. Update the daemon, controller and
`deploy/protected.caddy` together. Restarting the daemon signs everyone
out of that instance. Review and test each app before public use.

## What changes in v2

| Feature | What to deploy or check |
| --- | --- |
| Return to a bookmarked page after login | The new Caddy snippet sends the path to the daemon. No app change is needed. Only [simple paths](PROTOCOL.md#login-destinations) survive, without the query. |
| Recognize an expired login | Caddy adds `X-Spark-Login` to gateway 401s. Use [API recovery](#api-recovery) in the app to prompt for sign-in. See [browser troubleshooting](DEPLOY.md#7-accounts-and-troubleshooting) for 403s. |
| Per-site timeouts and persistent cookies | Existing accounts retain the 30-minute idle and 8-hour absolute limits. Persistence is opt-in for a whole site via [session policy](DEPLOY.md#session-policy). |
| Installable web app | The app must [request its manifest with credentials](#installable-web-apps). Keep icons and the manifest private. Service workers remain blocked. |
| Longer uploads and responses | The sample global Caddy settings now leave body and write timeouts unset. [Review listener limits](DEPLOY.md#5-put-caddy-in-front) across all sites before changing them. |

## Application contract

Use a dedicated hostname and a private Unix socket. Provide a link to
`/_auth/logout` for the confirmation page. When a signed-out visitor opens
`/reader/19?view=compact`, successful login returns to `/reader/19`.
Only simple paths from top-level GET navigations are saved. The gateway
drops query strings and stores no fragments. A direct visit to
`/_auth/login` returns to `/`. See [API recovery](#api-recovery).

* Every account has access to the whole app. A multi-user backend must
  require exactly one `X-App-User` and enforce data ownership itself.
  Never default to administrator or reuse an identifier that owns data.
* The app receives no Cookie, Authorization, Remote-* or client X-* headers.
  Caddy supplies its own proxy metadata and the verified username. HTTP
  Set-Cookie and permissive cross-origin response headers are removed.
  Apps requiring their own cookies, custom X-* headers or API tokens need
  a different, reviewed integration.
* GET and HEAD must be safe. Disable method override in the framework,
  including query and form overrides. Writes require an exact HTTPS Origin.
  Browser Fetch Metadata is required. No public exceptions, CORS clients,
  webhooks, service workers, upgrades or long-lived streams in this profile.
* A gate cannot secure code executing **inside** an authenticated origin.
  An app can act as its user, draw a fake login form or leak its own data.
  Each site needs distinct, generated credentials. Check for stored XSS,
  existing service workers and cached private data before migration. Use
  separate trusted login infrastructure with phishing-resistant MFA for
  sensitive data, administration or home control. This service has no MFA.

See [the protocol](PROTOCOL.md) for the socket and status contract.

## API recovery

For same-origin app requests, distinguish a missing or expired session from
an application-level 401. Caddy reserves this response header and removes
it from backend replies. The login form's own 401 has no hint.

```js
async function appFetch(path, options = {}) {
  const response = await fetch(path, {...options, mode: "same-origin"});
  if (response.status === 401 &&
      response.headers.get("X-Spark-Login") === "/_auth/login") {
    document.getElementById("sign-in").hidden = false;
    throw new Error("Sign in again to continue");
  }
  return response;
}
```

```html
<a id="sign-in" href="/_auth/login" target="_blank" rel="noopener" hidden>Sign in again</a>
```

Catch the error and keep unsaved edits in the original tab. Pause polling
and further writes. After login, confirm the account is unchanged using a
read-only app endpoint before offering a retry. Never replay writes
automatically or show one user's draft to a different account.

## Installable web apps

Use a same-origin manifest on an authenticated page. Include credentials
even on the same origin, as described in [MDN's manifest guide](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest).

```html
<link rel="manifest" href="/manifest.webmanifest" crossorigin="use-credentials">
```

Serve it as `application/manifest+json` with a name, a same-origin start URL,
standalone display mode and suitable icons (including 192 and 512 px PNGs).
Keep the manifest, favicon and icons behind the gate. The browser presents
the session to Caddy and the app receives only the verified identity.
The browser test checks Chromium's installability diagnostics after login
without a service worker. This does not provide offline use, push notifications
or a guarantee that a particular mobile browser offers installation.
Keep `worker-src 'none'` and `private, no-store` in place. The default
session lasts 30 minutes idle and at most eight hours. For a trusted device,
see [per-site lifetimes and cookie persistence](DEPLOY.md#session-policy).

## Build and verify from the spark-world checkout

Use Linux, the repository's matching Ada 2022 GNAT, GPRbuild, GNATprove and
GNATformat tools, GNU make, binutils, GCC, libmicrohttpd 1.x and libsodium with
development headers. The local build used GNAT FSF 16, libmicrohttpd 1.0.0,
libsodium 1.0.18 and Caddy 2.11.9 on Ubuntu 24.04 x86-64. Use patched
packages and repeat the checks on changes. The HTTP adapter requires
MHD_OPTION_SOCK_ADDR_LEN. The tests need Python 3.10+, curl, OpenSSL, Caddy and
for browser coverage Python Playwright with Chromium and NSS certutil
(package libnss3-tools on Debian and Ubuntu). Install Chromium's
system dependencies following the Playwright instructions for your OS.

```sh
cd apps/spark_auth
python3 -m venv /tmp/spark-auth-venv
. /tmp/spark-auth-venv/bin/activate
python3 -m pip install playwright
python3 -m playwright install chromium
# The manifest test needs full Chromium to request install icons.
export CHROMIUM=$(python3 -c 'from playwright.sync_api import sync_playwright
with sync_playwright() as p: print(p.chromium.executable_path)')
make build test flow prove format-check
make browser-test bench
make bundle
```

Run these as a regular user. You can also set CHROMIUM to another full
Chromium executable. The tests create disposable accounts, loopback TLS sites on an
ephemeral port and private Unix sockets. No DNS or host configuration
changes are needed. The clock test links a separate binary with a test
clock. Only the real daemon and account utility go into the archive.
The bundle target repeats the checks and produces `bin/spark-auth.tar.gz`
and its SHA-256 file. Build on the target architecture and a compatible
Linux userspace. The bundle does not include shared libraries or Caddy.

## Assurance and review

| Code | Property checked with GNATprove |
| --- | --- |
| Auth_Inputs | Identifier lookup, delimiter bounds and cookie parsing against a recursive model, including duplicate rejection |
| Auth_Paths | Valid paths round-trip exactly, all other inputs select root, and every stored destination satisfies the path grammar |
| Auth_Forms | Bounded form grammar and exact field decoding against a reference computation |
| Auth_Decisions | Allow iff the supplied browser context and credential select a live, enabled session. Exact owner and 204 mapping. Denial leaves state unchanged |
| Auth_Sessions | Uniqueness, expiry, four dedicated slots per account, insertion, refresh and revocation with frame conditions |
| Auth_Login | Single-use request and form binding, password attempt admission, matching single-use completion, rotation and rejection of stale results |
| Auth_Limits | Exact quota updates or no change on denial, without counter overflow |

The proof project includes all of `core/`. Equality of two fixed-length
digests is the one trusted body there, implemented by sodium_memcmp. The
proof assumes the supplied digest represents the parsed credential, fresh
random tokens, correct crypto results, a faithful clock, a valid immutable
account table and serialized access. The ghost models share primitives
with the implementation. Review the specifications against the intended
policy as well as checking the proof result.

The Ada shell in `src/` reads configuration, serializes state transitions
in a protected object, performs password work outside the lock, and
renders replies. The C adapter handles HTTP via libmicrohttpd, library
calls and the OS. The CLI, Caddy, service manager, browser, compiler and
app are outside the proof. No whole-process availability, constant-time
execution or immunity to phishing is claimed. The controller and runtime
can transiently hold plaintext in memory. Protect process access and
backups, and keep crash dumps and debug logging off.

For review, trace the field order in `src/auth_os.ads` and `src/http.c`,
the mapping from `Dispatch` to `Gate`, and every Caddy route that can reach
the app. Re-run the TLS and browser fixtures after changing any of these.
