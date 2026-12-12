/* Intercept only the test executable's calls. A short bulk write models
   damage confined to the addressed bank. Never tear the selector byte. */
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

extern ssize_t __real_pwrite(int, const void *, size_t, off_t);
extern int __real_fsync(int);

static int step;
static int hit(const char *mode) {
    const char *at = getenv("BT_STEP");
    const char *action = getenv("BT_ACTION");
    return at && action && atoi(at) == step && !strcmp(mode, action);
}

ssize_t __wrap_pwrite(int fd, const void *data, size_t n, off_t pos) {
    ++step;
    if (hit("before")) _exit(77);
    if (hit("error")) return -1;
    if (n > 1 && (hit("tear") || hit("short"))) {
        ssize_t wrote = __real_pwrite(fd, data, n / 2, pos);
        if (hit("tear")) _exit(77);
        return wrote;
    }
    ssize_t wrote = __real_pwrite(fd, data, n, pos);
    if (hit("after")) _exit(77);
    return wrote;
}

int __wrap_fsync(int fd) {
    ++step;
    if (hit("before")) _exit(77);
    if (hit("error")) return -1;
    int result = __real_fsync(fd);
    if (hit("after")) _exit(77);
    return result;
}
