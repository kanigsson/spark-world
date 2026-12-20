#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <errno.h>
#include <dirent.h>
#include <stdint.h>
#include <stdio.h>
#include <fcntl.h>
#include <limits.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/file.h>
#include <signal.h>
#include <pthread.h>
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

void host_open(const char *name, int length, int mode, int *fd, int *error)
{
    char path[PATH_MAX];
    *fd = -1;
    *error = path_bytes(path, name, length);
    if (*error) return;
    /* A slash after a symlink moves it into the traversed prefix. */
    if (mode != 4 && path[length - 1] == '/') {
        *error = EISDIR;
        return;
    }
    int flags;
    switch (mode) {
    case 0: flags = O_RDONLY; break;
    case 1: flags = O_WRONLY; break;
    case 2: flags = O_RDWR; break;
    case 3: flags = O_RDWR | O_CREAT | O_EXCL; break;
    case 4:
        while (length > 1 && path[length - 1] == '/') path[--length] = 0;
        flags = O_RDWR | O_TMPFILE;
        break;
    default: *error = EINVAL; return;
    }
    int f = open(path, flags | O_CLOEXEC | O_NOFOLLOW | O_NOCTTY, 0600);
    if (f < 0) {
        *error = errno;
        return;
    }
    *fd = above_standard(f, error);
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

_Static_assert(sizeof(intptr_t) <= sizeof(long long), "directory token");

static int base_fd(long long parent)
{
    return parent ? dirfd((DIR *)(intptr_t)parent) : AT_FDCWD;
}

void host_inspect(long long parent, const char *name, int length, int follow,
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
    if (fstatat(base_fd(parent), path, &st, follow ? 0 : AT_SYMLINK_NOFOLLOW) < 0) {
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

void host_opendir(long long parent, const char *name, int length,
                  long long *handle, int *error)
{
    char path[PATH_MAX];
    *handle = 0;
    *error = path_bytes(path, name, length);
    if (*error) return;
    while (length > 1 && path[length - 1] == '/') path[--length] = 0;
    int fd = openat(base_fd(parent), path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) {
        *error = errno;
        return;
    }
    fd = above_standard(fd, error);
    if (fd < 0) return;
    DIR *dir = fdopendir(fd);
    if (!dir) {
        *error = errno;
        close(fd);
        return;
    }
    *handle = (intptr_t)dir;
}

void host_next(long long handle, char *name, int capacity, int *length, int *error)
{
    *length = 0;
    memset(name, 0, capacity);
    errno = 0;
    struct dirent *entry = readdir((DIR *)(intptr_t)handle);
    *error = entry ? 0 : errno;
    if (!entry) return;
    size_t len = strlen(entry->d_name);
    if (len > (size_t)capacity) {
        *error = ENAMETOOLONG;
        return;
    }
    memcpy(name, entry->d_name, len);
    *length = (int)len;
}

void host_closedir(long long handle, int *error)
{
    *error = closedir((DIR *)(intptr_t)handle) == 0 ? 0 : errno;
}

void host_change(int action, const char *name, int length, int *error)
{
    char path[PATH_MAX];
    *error = path_bytes(path, name, length);
    if (*error) return;
    int result;
    switch (action) {
    case 0: result = mkdir(path, 0700); break;
    case 1: result = rmdir(path); break;
    case 2: result = unlink(path); break;
    default: *error = EINVAL; return;
    }
    if (result < 0) *error = errno;
}

void host_rename(const char *src, int slen, const char *dst, int dlen, int *error)
{
    char from[PATH_MAX], to[PATH_MAX];
    *error = path_bytes(from, src, slen);
    if (*error) return;
    *error = path_bytes(to, dst, dlen);
    if (*error) return;
    if (renameat2(AT_FDCWD, from, AT_FDCWD, to, RENAME_NOREPLACE) < 0)
        *error = errno;
}

/* Publish only after the data has reached the filesystem. No replacement. */
void host_publish(int fd, const char *name, int length, int *error)
{
    char path[PATH_MAX];
    *error = path_bytes(path, name, length);
    if (*error) return;
    if (fsync(fd) < 0) {
        *error = errno;
        return;
    }
    if (linkat(fd, "", AT_FDCWD, path, AT_EMPTY_PATH) == 0) return;
    *error = errno;
    /* Older kernels may require a capability for AT_EMPTY_PATH. */
    if (*error == ENOENT || *error == EPERM) {
        char source[64];
        int n = snprintf(source, sizeof source, "/proc/self/fd/%d", fd);
        if (n > 0 && (size_t)n < sizeof source)
            *error = linkat(AT_FDCWD, source, AT_FDCWD, path, AT_SYMLINK_FOLLOW) == 0
                   ? 0 : errno;
    }
}


void host_lock_open(const char *name, int length, int exclusive, int *fd, int *error)
{
    char path[PATH_MAX];
    *fd = -1;
    *error = path_bytes(path, name, length);
    if (*error) return;
    int flags = (exclusive ? O_RDWR : O_RDONLY) | O_CREAT | O_CLOEXEC
              | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY;
    int f = open(path, flags, 0600);
    if (f < 0) {
        *error = errno;
        return;
    }
    struct stat st;
    if (fstat(f, &st) < 0) *error = errno;
    else if (!S_ISREG(st.st_mode)) *error = EISDIR;
    if (*error) close(f);
    else *fd = above_standard(f, error);
}

void host_lock(int fd, int exclusive, int wait, int *error)
{
    int op = (exclusive ? LOCK_EX : LOCK_SH) | (wait ? 0 : LOCK_NB);
    int result;
    do {
        result = flock(fd, op);
    } while (result < 0 && errno == EINTR);
    *error = result == 0 ? 0 : errno;
}

void host_pipe(int nonblock_read, int nonblock_write, int *reader,
               int *writer, int *error)
{
    int fd[2];
    *reader = *writer = -1;
    *error = 0;
    if (pipe2(fd, O_CLOEXEC) < 0) {
        *error = errno;
        return;
    }
    fd[0] = above_standard(fd[0], error);
    if (!*error) fd[1] = above_standard(fd[1], error);
    if (!*error && ((nonblock_read && fcntl(fd[0], F_SETFL, O_NONBLOCK) < 0)
                 || (nonblock_write && fcntl(fd[1], F_SETFL, O_NONBLOCK) < 0)))
        *error = errno;
    if (*error) {
        if (fd[0] >= 0) close(fd[0]);
        if (fd[1] >= 0) close(fd[1]);
        return;
    }
    *reader = fd[0];
    *writer = fd[1];
}

void host_pipe_read(int fd, char *buf, int length, int *count, int *error)
{
    ssize_t n = read(fd, buf, length);
    *error = n < 0 ? errno : 0;
    *count = n < 0 ? 0 : (int)n;
}

void host_pipe_write(int fd, const char *data, int length, int *count, int *error)
{
    /* Mask only this thread's SIGPIPE. Preserve a pre-existing signal. */
    sigset_t block, old, pending;
    sigemptyset(&block);
    sigaddset(&block, SIGPIPE);
    *count = 0;
    *error = pthread_sigmask(SIG_BLOCK, &block, &old);
    if (*error) return;
    if (sigpending(&pending) < 0) {
        *error = errno;
    } else {
        ssize_t n = write(fd, data, length);
        *error = n < 0 ? errno : 0;
        *count = n < 0 ? 0 : (int)n;
        if (*error == EPIPE && !sigismember(&pending, SIGPIPE)) {
            const struct timespec zero = {0};
            while (sigtimedwait(&block, NULL, &zero) < 0 && errno == EINTR) {}
        }
    }
    pthread_sigmask(SIG_SETMASK, &old, NULL);
}
