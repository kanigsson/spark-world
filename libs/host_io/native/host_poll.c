#include <poll.h>
#include <errno.h>

void host_poll(int send, int receive, int errors, int timeout,
               int *a, int *b, int *c, int *error)
{
    struct pollfd p[] = {{send, POLLOUT, 0}, {receive, POLLIN, 0}, {errors, POLLIN, 0}};
    int n = poll(p, 3, timeout);
    *error = n < 0 ? errno : 0;
    *a = p[0].revents;
    *b = p[1].revents;
    *c = p[2].revents;
    if ((*a | *b | *c) & POLLNVAL) *error = EBADF;
}
