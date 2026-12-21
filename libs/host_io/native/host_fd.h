#pragma once
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

static int above_standard(int f, int *error)
{
    /* Keep the three borrowed standard descriptor numbers disjoint. */
    if (f < 3) {
        int moved = fcntl(f, F_DUPFD_CLOEXEC, 3);
        if (moved < 0) *error = errno;
        close(f);
        f = moved;
    }
    return f;
}
