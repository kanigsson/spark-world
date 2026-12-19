// Link only into bin/clock_test. Advance Linux boot time without a public hook.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

int64_t __wrap_auth_now(void)
{
    const char *path = getenv("TEST_CLOCK");
    long long value = -1;
    FILE *f = path ? fopen(path, "r") : NULL;
    if (f) {
        if (fscanf(f, "%lld", &value) != 1)
            value = -1;
        fclose(f);
    }
    return value;
}
