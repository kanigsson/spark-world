#include <poll.h>
#include <errno.h>

void host_poll(const int *fds, const int *writes, int count, int timeout,
               int *active, int *error)
{
    struct pollfd p[64];
    if (count < 1 || count > 64) {
        *error = EINVAL;
        return;
    }
    for (int i = 0; i < count; ++i)
        p[i] = (struct pollfd){fds[i], writes[i] ? POLLOUT : POLLIN, 0};
    int n = poll(p, count, timeout);
    *error = n < 0 ? errno : 0;
    for (int i = 0; i < count; ++i) {
        active[i] = n > 0 && p[i].revents != 0;
        if (n > 0 && (p[i].revents & POLLNVAL)) *error = EBADF;
    }
}
