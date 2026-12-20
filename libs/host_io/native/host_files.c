#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

_Static_assert(sizeof(int) == 4 && sizeof(long long) == 8, "Ada scalar ABI");

/* Ada passes counted byte strings. Never truncate or interpret a prefix. */
static int path_bytes(char out[PATH_MAX], const char *in, int len)
{
    if (len >= PATH_MAX) return ENAMETOOLONG;
    if (len <= 0 || memchr(in, 0, len)) return EINVAL;
    memcpy(out, in, len);
    out[len] = 0;
    return 0;
}

void host_open(const char *name, int length, int mode, int *fd, int *error)
{
    char path[PATH_MAX];
    *fd = -1;
    *error = path_bytes(path, name, length);
    if (*error) return;
    int flags;
    switch (mode) {
    case 0: flags = O_RDONLY; break;
    case 1: flags = O_WRONLY; break;
    case 2: flags = O_RDWR; break;
    case 3: flags = O_RDWR | O_CREAT | O_EXCL; break;
    default: *error = EINVAL; return;
    }
    int f = open(path, flags | O_CLOEXEC | O_NOFOLLOW | O_NOCTTY, 0600);
    if (f < 0) {
        *error = errno;
        return;
    }
    /* Keep the three borrowed standard descriptor numbers disjoint. */
    if (f < 3) {
        int moved = fcntl(f, F_DUPFD_CLOEXEC, 3);
        if (moved < 0) *error = errno;
        close(f);
        f = moved;
    }
    *fd = f;
}

void host_close(int fd, int *error)
{
    /* Linux releases the descriptor even on a delayed write error. */
    *error = close(fd) == 0 ? 0 : errno;
}


void host_offset(int fd, int op, long long value, long long *answer, int *error)
{
    *answer = 0;
    *error = 0;
    if (op == 2) {
        struct stat st;
        if (fstat(fd, &st) < 0) *error = errno;
        else if (!S_ISREG(st.st_mode)) *error = EINVAL;
        else if (st.st_size < 0) *error = EOVERFLOW;
        else *answer = st.st_size;
    } else {
        off_t pos = lseek(fd, value, op == 0 ? SEEK_CUR : SEEK_SET);
        if (pos < 0) *error = errno;
        else *answer = pos;
    }
}

void host_inspect(const char *name, int length, int follow,
                  int *kind, int *permissions, long long *size,
                  long long *seconds, int *nanos, int *error)
{
    char path[PATH_MAX];
    struct stat st;
    *kind = *permissions = *size = *seconds = *nanos = 0;
    *error = path_bytes(path, name, length);
    if (*error) return;
    /* A trailing slash forces symlink traversal even with lstat. */
    int end = length;
    if (!follow)
        while (end > 1 && path[end - 1] == '/') path[--end] = 0;
    if ((follow ? stat(path, &st) : lstat(path, &st)) < 0) {
        *error = errno;
        return;
    }
    if (end != length && !S_ISLNK(st.st_mode) && !S_ISDIR(st.st_mode)) {
        *error = ENOTDIR;
        return;
    }
    *kind = S_ISREG(st.st_mode) ? 0 : S_ISDIR(st.st_mode) ? 1 :
            S_ISLNK(st.st_mode) ? 2 : 3;
    *permissions = st.st_mode & 07777;
    *size = st.st_size;
    *seconds = st.st_mtim.tv_sec;
    *nanos = st.st_mtim.tv_nsec;
}
