#define _POSIX_C_SOURCE 200809L
#include <time.h>

/* Keep platform-specific clock identifiers and timespec layout in C. */
void host_clock(int monotonic, long long *seconds, int *nanos, int *error)
{
    struct timespec ts;
    *error = clock_gettime(monotonic ? CLOCK_MONOTONIC : CLOCK_REALTIME, &ts);
    *seconds = *error ? 0 : ts.tv_sec;
    *nanos = *error ? 0 : ts.tv_nsec;
}
