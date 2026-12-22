# Deployment runbook for a public home server

This example protects `notes.example.net` with instance ID `notes`. Replace
both throughout. Use one short, distinct ID per hostname, beginning with
a lowercase letter and using at most 20 lowercase letters, digits or
hyphens. Repeat the site-specific steps for each app. Caddy must terminate
TLS directly on this machine. There is no upstream CDN or trusted proxy in
this profile.

**Keep the old protection or a static 503 in place until the new site
passes acceptance.** Start with a disposable low-impact app. Keep a working
SSH session independent of web login and a second way to reach the machine.
The checks below can require downtime for other sites sharing Caddy.

## 1. Decide if the app is suitable

Read the [application contract and trust boundary](README.md). All routes
are private. Public internet reachability is via Caddy only. Do not deploy
this profile if the app requires a public exception, OAuth callback,
WebSocket, its own cookies, worker scripts or cross-origin API. Review
the app for unsafe GET handlers, method override support, persistent
scripts and untrusted HTML. An existing service worker can intercept even
a login navigation. Start on a clean origin or remove registrations and
site data on each client first.

Make a protected backup of the current Caddyfile, imports, service units,
app configuration and credentials. Record the release checksum and current
user grants. Plan downtime and test restoration. Have a second reviewer
check the routes, service permissions, proof assumptions and actual app
before public use. The test fixture does not review the app for you.

## 2. Transfer and test a release

For a source build use `make bundle` as described in [README.md](README.md).
For a binary release transfer the archive and digest over authenticated
SSH to a fresh private staging directory. Verify the digest against
the build machine independently. A digest alongside an archive alone
does not authenticate it. Never copy a working configuration, test clock,
runtime directory, development checkout or toolchain into a public web root.

The example uses an updated Ubuntu 24.04 system with systemd 255, Python 3,
OpenSSL, curl and a maintained Caddy 2 build. Install Caddy from a trusted
source using its [service instructions](https://caddyserver.com/docs/install).
On Debian 13 use a maintained upstream build or
[trixie-backports](https://backports.debian.org/Instructions/). Stock
Caddy 2.6.2 cannot expand the snippet arguments or use the logging
configuration. The tested Caddy release is listed in README.md. Check your installed build
with the actual fixtures. Earlier packaged versions may have different
directives and proxy behavior. The build host additionally needs
`libmicrohttpd-dev` and `libsodium-dev`. Use the filename in the digest
file. For a local `make bundle` set `archive=spark-auth.tar.gz` instead.

```sh
sudo apt-get update
sudo apt-get install libmicrohttpd12t64 libsodium23 python3 openssl curl file
archive=spark-auth-v2-linux-x86_64.tar.gz
sha256sum -c "$archive.sha256" && tar -xzf "$archive"
cd spark-auth
uname -m
file bin/spark_auth
ldd bin/spark_auth
caddy version
caddy validate --config deploy/Caddyfile
python3 tests/proxy.py
python3 tests/service.py
python3 tests/load.py
```

Run the checks as an ordinary user, with Python assertions enabled. The
tests use loopback, temporary directories and throwaway secrets. Ensure
the machine architecture and ABI match and no dependency is missing.
If any command fails, stop before installation. Rebuild from source if
needed. Record login latency, verification latency
and peak RSS on this host. Check memory and CPU headroom with all instances
hashing simultaneously. The example caps each service at 192 MiB. One
Argon2id operation uses 64 MiB plus overhead. The operating system, Caddy
and applications need their own headroom.

## 3. Install the program and isolate processes

Use a root-controlled install directory. These commands are for a new
installation. For upgrades see section 8. Inspect scripts and units
before installing. Keep the original service unit template name.

```sh
sudo install -d -m 0755 /usr/local/lib/spark-auth
sudo install -m 0755 bin/spark_auth bin/spark-authctl /usr/local/lib/spark-auth/
sudo install -d -m 0700 /etc/spark-auth
sudo install -m 0644 deploy/spark-auth@.service /etc/systemd/system/
sudo systemd-analyze verify /etc/systemd/system/spark-auth@.service
sudo systemctl daemon-reload

sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin spark-auth-notes
sudo usermod --append --groups spark-auth-notes caddy
```

Use a dedicated backend identity as well. In this example its Linux user
and group are both `notes`. Do **not** add it to any auth, Caddy, container
administration or other app group. Configure the backend to create only
`/run/notes/app.sock` in a private directory. For a systemd-managed app,
the following are relevant service settings. Keep the application's own
start command and explicitly set its bind address to that socket.

```ini
[Service]
User=notes
Group=notes
RuntimeDirectory=notes
RuntimeDirectoryMode=0750
UMask=0007
NoNewPrivileges=yes
```

```sh
sudo usermod --append --groups notes caddy
```

Only Caddy needs membership in both groups. Confirm the backend socket
is writable by group notes and inaccessible to other users. Ensure that
neither app can change Caddy's config, executable, service units or TLS
storage. Review writable paths, container port mappings, forwarded ports,
old reverse proxy routes and all IPv4 and IPv6 listeners. The host and
router should expose only the intended public services, normally TCP 80
and 443 for Caddy, optionally UDP 443 for HTTP/3, plus independently
secured administration. A loopback backend alone still permits other
local apps to bypass the gate.

## 4. Provision credentials

```sh
ctl=/usr/local/lib/spark-auth/spark-authctl
sudo "$ctl" notes init notes.example.net
sudo "$ctl" notes add-user alice
sudo "$ctl" notes list
sudo systemctl enable --now spark-auth@notes
sudo systemctl status spark-auth@notes
sudo journalctl -u spark-auth@notes -n 20
sudo stat /run/spark-auth-notes/{ui,verify}.sock /run/notes/app.sock
```

Run interactively from a trusted terminal. Use a password manager and
a unique, random password per app. The CLI accepts 16 to 256 UTF-8 bytes,
without NUL, newline or carriage return. Never put passwords in command
arguments, shell history or logs. For unattended provisioning supply a
protected file on standard input. A single trailing newline is removed.

The CLI locks the private directory, validates a temporary file with the
daemon, atomically replaces the account file and requests a restart after
each account change. The first add starts the service. Verify the result
each time. The file is `/etc/spark-auth/notes.conf`, mode 0600, owned by
root. The header binds the instance ID to a lowercase HTTPS host without
a scheme, path or trailing slash. Include a port only for nonstandard
HTTPS. Optional session settings follow the host on the same line (section 7).
Other rows contain unique usernames and encoded Argon2id hashes.
Use the CLI. The daemon rejects mismatched instances, duplicate accounts,
more than 16 users and hash profiles other than its fixed profile.
[Systemd credentials](https://man7.org/linux/man-pages/man5/systemd.exec.5.html)
give only the relevant instance a snapshot of that file.

The runtime directory should be owned by spark-auth-notes, mode 0750.
The sockets must be group writable, with no access for others. Verify
these tests and repeat the negative checks for each other app identity.

```sh
sudo -u caddy test -w /run/spark-auth-notes/verify.sock
sudo -u caddy test -w /run/spark-auth-notes/ui.sock
sudo -u caddy test -w /run/notes/app.sock
sudo -u notes test ! -x /run/spark-auth-notes
sudo -u notes test ! -r /etc/spark-auth/notes.conf
sudo -u caddy test ! -r /etc/spark-auth/notes.conf
sudo ss -lntup
sudo ss -lxnp
```

## 5. Put Caddy in front

Install the snippets and adapt the example site. **Do not overwrite a
shared Caddyfile.** On an existing server merge the global settings into
its single options block. Inspect the impact on other sites first. The
sample caps headers at 24 KB, header reads at 5 s and idle connections at 60 s.

**Tune the listener before deploying on a shared server.** The example
leaves [Caddy's body and write deadlines](https://caddyserver.com/docs/caddyfile/options)
at their defaults. Preserve existing limits if appropriate. These settings
affect every site on the listener. A 15 s body deadline gives an 8 MB
upload only 15 seconds even on mobile. A 30 s write deadline can cut off
a three-minute handler. Budget for upload, processing and response transfer
together. For example, test a 2 min upload and 6 min write limit if processing
takes 3 min. Set finite limits appropriate to your traffic, cap upload sizes
in the app and test slow clients. Keep the separate 2 s dial, 3 s verifier
and 8 s login response-header deadlines in protected.caddy. Session expiry
does not cancel work already admitted.

Keep strict host checking and redact request data in the default error
logger. Access logging is off in this example. If you enable it, apply
equivalent filtering and test actual logs including on failure.

```sh
sudo install -m 0644 deploy/protected.caddy deploy/global.caddy /etc/caddy/
```

The following is the full shape for a fresh `/etc/caddy/Caddyfile`. Import
the global file only if there is no separate global options block. Use
one protected import per exact hostname. The arguments are the literal
app ID, its auth directory, and the backend socket. Use absolute paths.

```caddyfile
import global.caddy
import protected.caddy

notes.example.net {
    import spark_protected notes /run/spark-auth-notes /run/notes/app.sock
}
```

Keep the order inside the snippet. There must be no earlier static handler,
file server, catch-all, alias, alternate domain or error handler that can
reach private content. The UI and verifier use separate sockets. The
expanded proxy permits only an explicit 204 decision with a valid user.
Do not replace it with a bare forward_auth shortcut. Preserve the
same-origin referrer policy. A no-referrer policy can produce a null
Origin on login POST, which is deliberately denied. The same-origin policy
already omits the referrer on external image requests. Use
`<img src="…" referrerpolicy="no-referrer">` to suppress it for an individual
image. Check HTML meta tags and element policies as well as HTTP headers.
For installable apps see [the authenticated manifest example](README.md#installable-web-apps).

The sample disables the [Caddy administration API](https://caddyserver.com/docs/api).
Do not leave a loopback admin listener accessible to the apps. With
admin off use a restart, including after group changes. A normal Caddy
reload relies on the admin API. Arrange public DNS and automatic HTTPS
for each hostname, checking both A and AAAA records. Avoid placing a
second caching proxy in front.

```sh
sudo -u caddy caddy validate --config /etc/caddy/Caddyfile
sudo systemctl restart caddy
sudo systemctl status caddy
sudo journalctl -u caddy -n 30
```

Validate with the actual systemd environment if your configuration uses
environment variables. Check that the running Caddy service uses the
file you validated. See [automatic HTTPS](https://caddyserver.com/docs/automatic-https)
for certificate issuance and renewal requirements.

## 6. Accept one site before expanding

1. From a machine outside the home network, run `deploy/check-edge notes.example.net`.
   The probe uses normal certificate validation and checks a forged username,
   a browser redirect and the reserved route. Optionally pass the intended
   IP as the second argument to check a specific listener. Test both address
   families when present. Inspect the backend log for zero calls during
   these checks. Confirm that old ports and DNS aliases expose no content.
2. In a clean browser open an existing simple deep link with a disposable
   query parameter. Confirm that the login URL contains only an opaque
   request ID and that signing in restores the path without its query.
   See [the path restrictions](PROTOCOL.md#login-destinations). Check the
   correct identity, submit a write, then sign out at `/_auth/logout`. Check back navigation
   and reload. Confirm the application never receives a password or auth
   cookie. Check the response has no-store and no cross-origin access.
   Do not log private headers to diagnose failures.
3. On a disposable site stop `spark-auth@notes` while signed in. The edge
   must return a 5xx with **no** additional backend calls. Restart it. The
   old session must no longer work. Check account removal and repeat after
   a reboot. Test two different credentials on sibling sites and make sure
   a cross-site write is denied. Test data separation in the app itself.
4. Inspect Caddy, application and auth logs under both success and failure.
   Use only synthetic secrets for this check. Check disk rotation, peak
   RSS, worker saturation and CPU while signed-in requests continue. Review
   the cold-start and rollback procedure. Stop here if any check fails.
5. Run one low-impact site first. Monitor certificate renewal, 5xx,
   rejections, throttling, service restarts and memory pressure. Add sites
   one at a time. Keep the application and OS updated along with Caddy,
   libsodium and libmicrohttpd. Re-test after each relevant update.

## 7. Accounts and troubleshooting

```sh
ctl=/usr/local/lib/spark-auth/spark-authctl
sudo "$ctl" notes add-user bob
sudo "$ctl" notes change-password alice
sudo "$ctl" notes disable-user bob
sudo systemctl status spark-auth@notes
sudo systemctl show spark-auth@notes -p MemoryCurrent -p MemoryPeak -p NRestarts
sudo journalctl -u spark-auth@notes --since today
```

Disable removes the row. All edits revoke the entire app's sessions by
restart. They do not change other sites. If a restart fails, assume the
previous process might still be serving until you have checked. Close
the route and stop the unit immediately. Only use `--offline DIR` on an
isolated private copy. It does not activate changes.

The browser fixture passed with Chromium 151 on desktop Linux. BOOX,
Android WebView and installed mobile apps need a device check. In browser
developer tools inspect the failing request and the 403 body. Expect
`Sec-Fetch-Site` on every request. A document navigation requires GET,
`Sec-Fetch-Mode: navigate` and `Sec-Fetch-Dest: document`. App fetches and
writes require `Sec-Fetch-Site: same-origin`. Writes also require the exact
HTTPS Origin with any nonstandard port. Check that proxies preserve these
fields. Never synthesize missing browser headers. If the device omits them,
use an updated browser. Some malformed requests fail earlier with a generic
400 or 403. Avoid sharing traces containing cookies, passwords or form tokens.

| Symptom | Checks |
| --- | --- |
| No login redirect | Use a modern HTTPS browser. Only top-level GET navigations redirect. A plain curl request can get 403. |
| 400 or 403 | Inspect the canonical hostname, ID, Origin, Fetch Metadata, duplicate cookies, form age and referrer policy. Reload the form if another tab replaced the form cookie. Do not relax origin checks. |
| 401 | With `X-Spark-Login`, [prompt for login](README.md#api-recovery). Otherwise check the app or the submitted login credentials. Expired writes must be retried deliberately after login. |
| 429 | One in-flight hash per app. Fixed 60-second windows admit 6 checks per account, 12 per peer bucket, 30 per app. Unknown names share a bucket. Keyed peer hashing into 256 buckets can cause shared throttling. Wait for the window, check session capacity and inspect the service. |
| 502 or 503 | Check both services, socket ownership, Caddy's effective groups, service logs and resource limits. Never temporarily proxy around the gate. |

### Session policy

Existing files keep the defaults. Use this optional profile only on a
trusted personal device. It changes **every user and device of this site**.
An unattended device or a copied cookie can retain access longer. Use
screen locking and restart the instance immediately if a device is lost.

```sh
# 24 hours idle, seven days absolute, survive a browser restart
sudo "$ctl" notes policy --idle-ttl 86400 --abs-ttl 604800 --persistent
sudo "$ctl" notes list
sudo systemctl status spark-auth@notes
```

To revert all three settings use `sudo "$ctl" notes policy --reset`. Each policy edit restarts
the instance, discarding all sessions. Omitted flags preserve settings.
`--no-persistent` restores a session cookie. The header suffix for this
profile is `idle_ttl=86400 abs_ttl=604800 persistent=true`. TTLs are whole
decimal seconds. Idle must be between 1 and 604800 (7 days), absolute
between 1 and 2592000 (30 days), and idle cannot exceed absolute. The
daemon rejects invalid settings. For rollback to an older binary, remove
the suffix with the new controller before downgrading.

By default the cookie has no explicit lifetime. Some browsers restore
session cookies. With persistence its Max-Age is the absolute limit and
does not extend on refresh. The server still checks both deadlines, even
if a browser retains a stale cookie. Sessions never survive daemon restart.
Verify login, browser restart, expiry and logout on the actual device.

There are four session slots per user. At capacity sign out on another
device, wait for expiry, or restart the instance. Default inactivity expiry is
30 minutes and absolute lifetime is 8 hours, including suspended time.
Any permitted request, including background polling, refreshes idle time.
A request already admitted can still complete after logout. Each form is
single-use and expires at five minutes. The newest 256 forms and 256 login
destinations are retained separately. An attacker can consume login capacity or displace pending forms.
Rate limiting cannot ensure availability or stop a saturated network.
The eight-second completion deadline rejects late results. It cannot
interrupt a stuck native hash. Restart on sustained worker failure.

The service records readiness, coarse HTTP error codes and cookie-changing
redirects in the unit journal. Count events per unit and time range. It
does not record usernames or raw requests. The CLI has no email recovery,
password reset links or online administration.

## 8. Shutdown, backup and upgrade

**Emergency closure.** Stop the auth instance and verify the backend no
longer sees traffic. If routing itself is suspect, stop the backend first.
For a stable maintenance response replace the entire affected site block
with the following, retaining global protection for other sites.

```caddyfile
notes.example.net {
    respond 503
}
```

Validate the live file and restart Caddy. Verify the public response.
Never remove just the auth handler. Investigate suspected compromise from
a trusted host. Revoke sessions by restarting the instance, replace affected
passwords, check the app and browser for persistent code, and review access
to neighboring services before reopening.

Keep encrypted, access-controlled backups of the account files, Caddy
configuration and unit files, plus the last known-good bundle. Do not
back up runtime sockets or sessions. An old account file can re-enable
removed users and old passwords. Compare grants with the current record
and reconcile before restoring. Check each file with
`sudo /usr/local/lib/spark-auth/spark_auth notes /etc/spark-auth/notes.conf --check`.

### Upgrade v1 to v2

The example assumes `notes` is the existing v1 instance. Substitute its
actual ID and installed paths. Run the commands from the extracted
`spark-auth/` directory. Stop at any failure.

1. Complete sections 1 and 2, including backups and the staged tests.
   Identify every instance using the shared executables and every site
   importing the snippet. Compare the installed files with `deploy/`,
   including local edits and systemd overrides. The supplied unit template
   is unchanged from v1. Keep the existing accounts, OS users and socket
   paths. **Do not run `init` on the existing site.**
2. Arrange a maintenance window. Replace each affected site block with
   the 503 block above, validate and restart Caddy as in section 5, and
   confirm each hostname returns 503 from outside. Leave other sites intact.
   Stop all affected auth units before replacing the shared files.

   ```sh
   sudo systemctl stop spark-auth@notes
   sudo install -m 0755 bin/spark_auth bin/spark-authctl /usr/local/lib/spark-auth/
   # For an unmodified v1 snippet at the standard path only
   sudo install -m 0644 deploy/protected.caddy /etc/caddy/protected.caddy
   ```

3. Use the v2 snippet for both `X-Spark-Path` and `X-Spark-Login`.
   If the snippet was customized or inlined, merge those changes into the
   actual configuration. Keep the site's existing import arguments.
   Review the shared timeouts in section 5. There is no need to replace
   the global options block to enable v2. If you changed a unit, verify
   it and run `sudo systemctl daemon-reload`.
4. Validate each account file and start its instance while the 503 is
   still in place. Check status, socket access and isolation as in section 4.
   Existing files use the default session policy. All old sessions expire.

   ```sh
   sudo /usr/local/lib/spark-auth/spark_auth notes /etc/spark-auth/notes.conf --check
   sudo systemctl start spark-auth@notes
   sudo systemctl status spark-auth@notes
   ```

5. Restore the protected site blocks, validate and restart Caddy as in
   section 5. Repeat section 6 on the existing site before adding another.
   Also check a signed-out same-origin API request in browser developer
   tools. Expect 401 with `X-Spark-Login: /_auth/login`. An application
   401 must lack this header. Check any manifest and session settings on
   the intended device.

### Roll back to v1

Close the affected sites with the same 503 procedure. While v2 is still
installed, run `sudo /usr/local/lib/spark-auth/spark-authctl notes policy --reset`
for each site with v2 policy options, substituting its ID. This restarts
that instance and removes the header suffix that v1 cannot read. Stop
the units. Restore the previous daemon, controller, protected snippet
and any changed global settings or units. Validate the current account
files with the restored daemon. Repeat the startup and protected route
checks above using v1's expected behavior. Keep any site that depends on
v2 closed. If rollback fails, leave the affected sites closed.

## 9. Add a second site

For example, keep `notes` and add `photos.example.net` with ID `photos`.
Check the second app against section 1 first. Keep its hostname closed
while staging. The two sites share installed programs and the Caddy
snippet. Each needs its own backend, service identity, account file,
runtime directory and socket paths.

1. Repeat only the site-specific parts of sections 3 and 4 for `photos`.
   Create `spark-auth-photos`, isolate the `photos` backend, grant Caddy
   access to both socket groups and provision distinct credentials.

   ```sh
   ctl=/usr/local/lib/spark-auth/spark-authctl
   sudo "$ctl" photos init photos.example.net
   sudo "$ctl" photos add-user alice
   sudo systemctl enable --now spark-auth@photos
   sudo systemctl status spark-auth@photos
   ```

   Check neither backend can access either site's auth sockets or
   credentials, or the other backend's socket.
2. Apply [session policy](#session-policy) only to the intended instance
   if required. Check [app integration](README.md#what-changes-in-v2).
   Add this block beside the existing site, importing the snippet
   definition only once in the Caddyfile.

   ```caddyfile
   photos.example.net {
       import spark_protected photos /run/spark-auth-photos /run/photos/app.sock
   }
   ```

3. Validate and restart Caddy as in section 5 so it picks up the new
   groups. Run `deploy/check-edge` for **both** hostnames and repeat
   section 6. Signing in to one site must leave the other signed out.
   If the new site fails, close its block with a 503 and recheck the
   first site.
