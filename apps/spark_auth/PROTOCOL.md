# Interface between Caddy and one instance

The caller is the local Caddy account. The daemon accepts no IP connections.
Use the literal site ID, the original Host including any nonstandard port,
and a peer IP from Caddy. The verifier receives the original method as
X-Spark-Method. Forwarding headers and request paths never confer privileges.

| Socket | HTTP request | Additional condition | Successful result |
| --- | --- | --- | --- |
| ui.sock | GET /_auth/login or /_auth/logout | top-level navigation | 200 with a short-lived form |
| ui.sock | POST to the same endpoints | exact HTTPS Origin, browser cookie and single-use form token | 303 to / on login or /_auth/login on logout |
| verify.sock | GET /verify | original GET or HEAD, or POST/PUT/PATCH/DELETE with exact HTTPS Origin | 204 and X-Spark-Decision allow and X-Spark-User |
| either | everything else | | reject |

Require browser fetch metadata. Cross-origin requests may only navigate to
a document with GET. Reject foreign or repeated Origin even on safe requests.
Missing session redirects only a document navigation GET. Other missing
sessions get 401. Caddy adds `X-Spark-Login: /_auth/login` to verifier
401 responses only and strips that field from app replies. Invalid context
gets 403 with static troubleshooting text where available. Throttling gets 429. Errors and
unexpected replies must never reach the app. A 303 cannot replay a write.

Allow at most 8192 bytes of Cookie fields and 4096 bytes of form data.
Each credential cookie must occur once, with exactly 64 lowercase hex digits.
Support up to 16 accounts with 4 sessions each. Identifiers consist of 1 to 32
lowercase ASCII letters, digits or hyphens. Each app has a separate namespace.
