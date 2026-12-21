#define _GNU_SOURCE
#include "host_fd.h"
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/socket.h>
#include <netdb.h>
#include <netinet/in.h>
#include <sys/un.h>

/* Matches Host_IO.Sockets.Endpoint. Keep all unused bytes zero. */
struct endpoint {
    int kind, length, port;
    uint32_t scope;
    char data[108];
};

union address {
    struct sockaddr sa;
    struct sockaddr_in v4;
    struct sockaddr_in6 v6;
    struct sockaddr_un local;
    struct sockaddr_storage storage;
};

enum { IP4, IP6, LOCAL };
static const int families[] = { AF_INET, AF_INET6, AF_UNIX };

static int unpack(const struct endpoint *e, union address *a, socklen_t *len)
{
    memset(a, 0, sizeof(*a));
    switch (e->kind) {
    case IP4:
        a->v4.sin_family = AF_INET;
        a->v4.sin_port = htons(e->port);
        memcpy(&a->v4.sin_addr, e->data, 4);
        *len = sizeof(a->v4);
        break;
    case IP6:
        a->v6.sin6_family = AF_INET6;
        a->v6.sin6_port = htons(e->port);
        a->v6.sin6_scope_id = e->scope;
        memcpy(&a->v6.sin6_addr, e->data, 16);
        *len = sizeof(a->v6);
        break;
    case LOCAL:
        if (e->length < 1 || e->length >= (int)sizeof(a->local.sun_path) ||
            memchr(e->data, 0, e->length)) return EINVAL;
        a->local.sun_family = AF_UNIX;
        memcpy(a->local.sun_path, e->data, e->length);
        *len = offsetof(struct sockaddr_un, sun_path) + e->length + 1;
        break;
    default:
        return EAFNOSUPPORT;
    }
    return 0;
}

static int pack(const struct sockaddr *a, socklen_t len, struct endpoint *e)
{
    memset(e, 0, sizeof(*e));
    if (!len || a->sa_family == AF_UNIX) {
        e->kind = LOCAL;
        size_t base = offsetof(struct sockaddr_un, sun_path);
        if (len <= base) return 0;
        const char *path = ((const struct sockaddr_un *)a)->sun_path;
        if (len - base > sizeof(e->data)) return ENAMETOOLONG;
        if (!path[0]) return EAFNOSUPPORT; /* abstract namespace */
        size_t n = strnlen(path, len - base);
        if (n >= sizeof(e->data)) return ENAMETOOLONG;
        e->length = n;
        memcpy(e->data, path, n);
    } else if (a->sa_family == AF_INET && len >= sizeof(struct sockaddr_in)) {
        const struct sockaddr_in *v4 = (const struct sockaddr_in *)a;
        e->kind = IP4;
        e->port = ntohs(v4->sin_port);
        memcpy(e->data, &v4->sin_addr, 4);
    } else if (a->sa_family == AF_INET6 && len >= sizeof(struct sockaddr_in6)) {
        const struct sockaddr_in6 *v6 = (const struct sockaddr_in6 *)a;
        e->kind = IP6;
        e->port = ntohs(v6->sin6_port);
        e->scope = v6->sin6_scope_id;
        memcpy(e->data, &v6->sin6_addr, 16);
    } else return EAFNOSUPPORT;
    return 0;
}

void host_socket(int kind, int datagram, int reuse, int only6, int *fd, int *error)
{
    *fd = -1;
    *error = 0;
    if (kind < IP4 || kind > LOCAL) {
        *error = EAFNOSUPPORT;
        return;
    }
    int flags = (datagram ? SOCK_DGRAM : SOCK_STREAM) | SOCK_CLOEXEC | SOCK_NONBLOCK;
    int f = socket(families[kind], flags, 0);
    if (f < 0) {
        *error = errno;
        return;
    }
    if ((kind == IP6 && setsockopt(f, IPPROTO_IPV6, IPV6_V6ONLY, &only6, sizeof only6)) ||
        (kind != LOCAL && reuse && setsockopt(f, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof reuse))) {
        *error = errno;
        close(f);
        return;
    }
    *fd = above_standard(f, error);
}

void host_socket_start(int fd, const struct endpoint *target, int op,
                       int backlog, int *error)
{
    union address a;
    socklen_t len;
    *error = unpack(target, &a, &len);
    if (*error) return;
    if (op == 1) {
        if (connect(fd, &a.sa, len) < 0) *error = errno;
    } else if (bind(fd, &a.sa, len) < 0 || (op == 0 && listen(fd, backlog) < 0))
        *error = errno;
}

void host_socket_bound(int fd, struct endpoint *value, int *error)
{
    union address a;
    socklen_t len = sizeof a;
    memset(value, 0, sizeof(*value));
    *error = getsockname(fd, &a.sa, &len) < 0 ? errno : pack(&a.sa, len, value);
}

void host_socket_finish(int fd, int *error)
{
    int pending;
    socklen_t len = sizeof pending;
    *error = getsockopt(fd, SOL_SOCKET, SO_ERROR, &pending, &len) < 0 ? errno : pending;
}

void host_socket_accept(int fd, struct endpoint *peer, int *new_fd, int *error)
{
    union address a;
    socklen_t len = sizeof a;
    *new_fd = -1;
    memset(peer, 0, sizeof(*peer));
    int f = accept4(fd, &a.sa, &len, SOCK_CLOEXEC | SOCK_NONBLOCK);
    if (f < 0) {
        *error = errno;
        return;
    }
    *error = pack(&a.sa, len, peer);
    if (*error) close(f);
    else *new_fd = above_standard(f, error);
}

void host_socket_read(int fd, char *buf, int size, int *n, int *error)
{
    ssize_t r = recv(fd, buf, size, 0);
    *error = r < 0 ? errno : 0;
    *n = r < 0 ? 0 : (int)r;
}

void host_socket_write(int fd, const char *data, int size, int *n, int *error)
{
    ssize_t r = send(fd, data, size, MSG_NOSIGNAL);
    *error = r < 0 ? errno : 0;
    *n = r < 0 ? 0 : (int)r;
}

void host_socket_shutdown(int fd, int *error)
{
    *error = shutdown(fd, SHUT_WR) < 0 ? errno : 0;
}

void host_socket_send(int fd, const struct endpoint *target,
                      const char *data, int length, int *error)
{
    union address a;
    socklen_t len;
    *error = unpack(target, &a, &len);
    if (*error) return;
    ssize_t n = sendto(fd, data, length, MSG_NOSIGNAL, &a.sa, len);
    *error = n < 0 ? errno : n == length ? 0 : EIO;
}

void host_socket_receive(int fd, char *buffer, int length, struct endpoint *peer,
                         int *size, int *error)
{
    union address a;
    socklen_t len = sizeof a;
    memset(peer, 0, sizeof(*peer));
    ssize_t n = recvfrom(fd, buffer, length, MSG_TRUNC, &a.sa, &len);
    *size = n < 0 ? 0 : (int)n;
    *error = n < 0 ? errno : pack(&a.sa, len, peer);
}

/* Resolver statuses are independent of errno. */
enum { FOUND, MORE, MISSING, RETRY, FAILED };

void host_resolve(const char *host, const char *service, int hlen, int slen,
                  int udp, int capacity, struct endpoint *matches,
                  int *n, int *status)
{
    char name[1025], port[256];
    struct addrinfo hints = {.ai_family = AF_UNSPEC,
                             .ai_socktype = udp ? SOCK_DGRAM : SOCK_STREAM,
                             .ai_protocol = udp ? IPPROTO_UDP : IPPROTO_TCP};
    struct addrinfo *head;
    *n = 0;
    if (capacity) memset(matches, 0, capacity * sizeof(*matches));
    memcpy(name, host, hlen);
    name[hlen] = 0;
    memcpy(port, service, slen);
    port[slen] = 0;
    int err = getaddrinfo(name, port, &hints, &head);
    if (err) {
        *status = err == EAI_AGAIN ? RETRY :
                  err == EAI_NONAME || err == EAI_SERVICE ? MISSING : FAILED;
        return;
    }
    *status = MISSING;
    for (struct addrinfo *p = head; p; p = p->ai_next) {
        if (p->ai_family != AF_INET && p->ai_family != AF_INET6) continue;
        if (*n == capacity) {
            *status = MORE;
            break;
        }
        if (pack(p->ai_addr, p->ai_addrlen, &matches[*n])) {
            *status = FAILED;
            *n = 0;
            break;
        }
        ++*n;
        *status = FOUND;
    }
    freeaddrinfo(head);
}
