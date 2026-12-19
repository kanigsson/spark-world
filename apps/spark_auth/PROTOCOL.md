# Interface between Caddy and one instance

The caller is the local Caddy account. The daemon accepts no IP connections.
Use the literal site ID, the original Host including any nonstandard port,
and a peer IP from Caddy. The verifier receives the original method as
X-Spark-Method. Forwarding headers and request paths never confer privileges.

| Socket | HTTP request | Additional condition | Successful result |
| --- | --- | --- | --- |
| ui.sock | GET /_auth/login or /_auth/logout | top-level navigation | 200 with a short-lived form |
| ui.sock | POST to the same endpoints | exact HTTPS Origin, browser cookie and single-use form token | 303 to the stored path or / on login or /_auth/login on logout |
| verify.sock | GET /verify | original GET or HEAD, or POST/PUT/PATCH/DELETE with exact HTTPS Origin | 204 and X-Spark-Decision allow and X-Spark-User |
| either | everything else | | reject |

Require browser fetch metadata. Cross-origin requests may only navigate to
a document with GET. Reject foreign or repeated Origin even on safe requests.
Missing session redirects only a document navigation GET. Other missing
sessions get 401. Caddy adds `X-Spark-Login: /_auth/login` to verifier
401 responses only and strips that field from app replies. Invalid context
gets 403 with static troubleshooting text where available. Throttling
gets 429. Errors and unexpected replies must never reach the app. A 303 cannot replay a write.

Allow at most 8192 bytes of Cookie fields and 4096 bytes of form data.
Each credential cookie must occur once, with exactly 64 lowercase hex digits.
Support up to 16 accounts with 4 sessions each. Identifiers consist of 1 to 32
lowercase ASCII letters, digits or hyphens. Each app has a separate namespace.

## Login destinations

After removing client X-* headers, Caddy supplies X-Spark-Path on the
verifier socket from the original escaped URI with the query removed.
Only a 303 decision for a document GET can create a return request.
The path must start with one slash and contain at most 1024 ASCII bytes.
Segments use letters, digits, hyphen, underscore, tilde and dot. A trailing
slash is fine. Reject empty interior segments, segments starting with dot,
percent escapes and the entire case-insensitive `/_auth` namespace.
An absent, root or unsupported path gives a plain redirect to `/_auth/login`.

For eligible paths the verifier stores the destination under the digest of
a fresh random identifier and returns `/_auth/login?request=<64 hex digits>`.
Only this GET accepts a query argument. An identifier confers no access.
Opening the login page consumes the identifier and binds its destination
to a new single-use form. A direct login, unknown, reused, displaced or
expired identifier selects `/`. Unexpected parameters and repeated keys
are rejected. No target comes from a hidden field or a POST parameter.
The form posts to the clean login endpoint. Only a successful matching
password job can return the bound path. The redirected GET passes through
the full gate again. Reloading the login form or retrying after a failed
password can lose the destination. Reopen the original link to restore it.

Return requests and forms each have a separate 256-entry ring per instance
and a five-minute lifetime. Treat the login URL as private. Use the original
app URL for bookmarks. Never put credentials in paths or queries.
