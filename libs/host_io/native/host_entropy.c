#include <sys/random.h>
#include <errno.h>

void host_entropy(char *data, int length, int *count)
{
    ssize_t n;
    do {
        n = getrandom(data, length, 0);
    } while (n < 0 && errno == EINTR);
    *count = n > 0 ? (int)n : 0;
}
