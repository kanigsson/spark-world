// Linux transport. Only the Ada callback has access to the policy and store.
#define _GNU_SOURCE
#include <microhttpd.h>
#include <sodium.h>
#include <stdint.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/file.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

static const char *const names[] = {
    "Host", "X-Spark-App", "X-Spark-Method", "Origin", "Sec-Fetch-Site",
    "Sec-Fetch-Mode", "Sec-Fetch-Dest", "X-Spark-Peer", "Content-Type",
    "X-Spark-Path"
};
#define COUNT (sizeof names / sizeof names[0])
struct request {
    struct MHD_Connection *conn;
    const char *fields[COUNT], *request_id;
    char cookies[8193], body[4097];
    size_t used, loaded;
    int invalid;
};
extern int auth_handle(struct request *, int, const char *, const char *);

static enum MHD_Result field(void *ctx, enum MHD_ValueKind kind,
                             const char *key, size_t n, const char *val, size_t len)
{
    (void)kind;
    struct request *r = ctx;
    if (!key || !val || strlen(key) != n || strlen(val) != len)
        goto bad;
    if (!strcasecmp(key, "Cookie")) {
        if (!len || r->used + len + !!r->used >= sizeof r->cookies)
            goto bad;
        if (r->used)
            r->cookies[r->used++] = ';';
        memcpy(r->cookies + r->used, val, len + 1);
        r->used += len;
    }
    for (size_t i = 0; i < COUNT; i++) {
        if (!strcasecmp(key, names[i])) {
            int path = !strcmp(names[i], "X-Spark-Path");
            if (r->fields[i] || !len || (!path && len > 512))
                goto bad;
            // No truncation. An oversized path cannot be a destination.
            r->fields[i] = path && len > 1024 ? "/" : val;
        }
    }
    return MHD_YES;
bad:
    r->invalid = 1;
    return MHD_NO;
}

const char *auth_field(struct request *r, unsigned int i)
{
    if (i < COUNT)
        return r->fields[i] ? r->fields[i] : "";
    if (i == COUNT)
        return r->cookies;
    if (i == COUNT + 1)
        return r->body;
    if (i == COUNT + 2)
        return r->request_id ? r->request_id : "";
    abort();
}

int auth_send(struct request *r, unsigned int status, const char *user,
              const char *location, const char *cookie, const char *html)
{
    struct MHD_Response *resp = MHD_create_response_from_buffer(
        strlen(html), (void *)html, MHD_RESPMEM_MUST_COPY);
    if (!resp)
        return MHD_NO;
    int ok = MHD_NO;
    if (!MHD_add_response_header(resp, "Content-Type", "text/html; charset=utf-8") ||
        !MHD_add_response_header(resp, "Cache-Control", "no-store") ||
        !MHD_add_response_header(resp, "Content-Security-Policy",
          "default-src 'none'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'"))
        goto out;
    if (status == 204 && (!*user ||
        !MHD_add_response_header(resp, "X-Spark-Decision", "allow") ||
        !MHD_add_response_header(resp, "X-Spark-User", user)))
        goto out;
    if (*location && !MHD_add_response_header(resp, "Location", location))
        goto out;
    if (*cookie && !MHD_add_response_header(resp, "Set-Cookie", cookie))
        goto out;
    if (status >= 400 || (status == 303 && *cookie))
        fprintf(stderr, "reply=%u\n", status);
    ok = MHD_queue_response(r->conn, status, resp);
out:
    MHD_destroy_response(resp);
    return ok;
}

static void done(void *cls, struct MHD_Connection *c, void **ptr,
                 enum MHD_RequestTerminationCode reason)
{
    (void)cls; (void)c; (void)reason;
    if (*ptr) {
        sodium_memzero(*ptr, sizeof(struct request));
        free(*ptr);
        *ptr = NULL;
    }
}

// Only the login GET can carry one opaque request identifier. The Ada
// adapter checks its alphabet before looking it up. Never accept a URL.
static enum MHD_Result argument(void *ctx, enum MHD_ValueKind kind,
                                const char *key, size_t n, const char *val, size_t len)
{
    (void)kind;
    struct request *r = ctx;
    if (r->request_id || !key || n != 7 || memcmp(key, "request", 7) ||
        !val || len != 64 || strlen(val) != len) {
        r->invalid = 1;
        return MHD_NO;
    }
    r->request_id = val;
    return MHD_YES;
}

static enum MHD_Result receive(void *cls, struct MHD_Connection *conn,
                               const char *path, const char *method,
                               const char *version, const char *data,
                               size_t *size, void **ptr)
{
    (void)version;
    struct request *r = *ptr;
    if (!r) {
        *ptr = r = calloc(1, sizeof *r);
        if (!r)
            return MHD_NO;
        r->conn = conn;
        if (MHD_get_connection_values_n(conn, MHD_HEADER_KIND, field, r) < 0 ||
            MHD_get_connection_values_n(conn, MHD_GET_ARGUMENT_KIND, argument, r) < 0 ||
            r->invalid || (r->request_id && (!cls || strcmp(method, "GET") ||
                                             strcmp(path, "/_auth/login"))))
            return auth_send(r, 400, "", "", "", "");
        return MHD_YES;
    }
    if (*size) {
        // MHD permits a response only outside an upload callback.
        if (*size >= sizeof r->body - r->loaded || memchr(data, 0, *size))
            r->invalid = 1;
        if (!r->invalid) {
            memcpy(r->body + r->loaded, data, *size);
            r->loaded += *size;
        }
        *size = 0;
        return MHD_YES;
    }
    if (r->invalid)
        return auth_send(r, 413, "", "", "", "");
    return auth_handle(r, cls != NULL, path, method);
}

static struct MHD_Daemon *start(const char *dir, const char *name, int ui)
{
    struct sockaddr_un addr = {.sun_family = AF_UNIX};
    int n = snprintf(addr.sun_path, sizeof addr.sun_path, "%s/%s.sock", dir, name);
    if (n < 0 || (size_t)n >= sizeof addr.sun_path)
        return NULL;
    // RuntimeDirectory is private and the main process holds its lock.
    unlink(addr.sun_path);
    unsigned flags = MHD_USE_INTERNAL_POLLING_THREAD | MHD_USE_POLL;
    if (ui)
        flags |= MHD_USE_THREAD_PER_CONNECTION;
    static int tag;
    return MHD_start_daemon(flags, 0, NULL, NULL, receive, ui ? &tag : NULL,
        MHD_OPTION_SOCK_ADDR_LEN, (socklen_t)sizeof addr, &addr,
        MHD_OPTION_CLIENT_DISCIPLINE_LVL, 1,
        MHD_OPTION_CONNECTION_MEMORY_LIMIT, (size_t)65536,
        MHD_OPTION_CONNECTION_LIMIT, ui ? 12u : 64u,
        MHD_OPTION_CONNECTION_TIMEOUT, 6u,
        MHD_OPTION_NOTIFY_COMPLETED, done, NULL, MHD_OPTION_END);
}


static unsigned char peer_key[crypto_shorthash_KEYBYTES];

int auth_serve(const char *dir)
{
    int fd = open(dir, O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
    struct stat st;
    if (fd < 0 || fstat(fd, &st) || st.st_uid != geteuid() ||
        (st.st_mode & 0027) || flock(fd, LOCK_EX | LOCK_NB))
        return -1;
    umask(0007);
    signal(SIGPIPE, SIG_IGN);
    randombytes_buf(peer_key, sizeof peer_key);
    if (!start(dir, "verify", 0) || !start(dir, "ui", 1))
        return -1;
    fprintf(stderr, "ready\n");
    for (;;)
        pause();
}

int64_t auth_now(void)
{
    struct timespec t;
    if (clock_gettime(CLOCK_BOOTTIME, &t))
        return -1;
    return t.tv_sec;
}

int auth_peer(const char *address)
{
    unsigned char hash[crypto_shorthash_BYTES];
    if (crypto_shorthash(hash, (const unsigned char *)address,
                         strlen(address), peer_key))
        abort();
    return hash[0];
}

void auth_random(char *hex)
{
    unsigned char raw[32];
    char buf[65];
    randombytes_buf(raw, sizeof raw);
    sodium_bin2hex(buf, sizeof buf, raw, sizeof raw);
    memcpy(hex, buf, 64);
    sodium_memzero(raw, sizeof raw);
    sodium_memzero(buf, sizeof buf);
}

void auth_digest(char *out, const char *hex)
{
    if (crypto_generichash((unsigned char *)out, 32,
        (const unsigned char *)hex, 64, NULL, 0))
        abort();
}

int auth_valid_hash(const char *encoded)
{
    const char prefix[] = "$argon2id$v=19$m=65536,t=2,p=1$";
    return strlen(encoded) == 97 && !strncmp(encoded, prefix, sizeof prefix - 1)
        && crypto_pwhash_str_needs_rehash(encoded, 2, 67108864) == 0;
}

int auth_password(const char *encoded, char *password, unsigned int len)
{
    int ok = crypto_pwhash_str_verify(encoded, password, len) == 0;
    sodium_memzero(password, len);
    return ok;
}
