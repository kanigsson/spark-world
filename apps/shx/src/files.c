// Linux file boundary for a single shx process and one open document.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

// Keep this lock until process exit, even when replacing the recovery file.
int shx_lock(const char *dir, const char *name)
{
    struct stat s;
    if (mkdir(dir, 0700) && errno != EEXIST) return -1;
    if (lstat(dir, &s) || !S_ISDIR(s.st_mode) || s.st_uid != geteuid()
        || (s.st_mode & 077)) return -1;
    int fd = open(name, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return -1;
    return flock(fd, LOCK_EX | LOCK_NB);
}

// -1 means absent, -2 means unreadable or too large. Do not follow a
// final symlink, block on a FIFO, or edit one name of a hard-linked file.
static int load(const char *name, char *data, int capacity, struct stat *s)
{
    int fd = open(name, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return errno == ENOENT ? -1 : -2;
    int n = 0;
    if (fstat(fd, s) || !S_ISREG(s->st_mode) || s->st_nlink != 1
        || s->st_size > capacity) goto fail;
    while (n < capacity) {
        ssize_t r = read(fd, data + n, capacity - n);
        if (r < 0) goto fail;
        if (!r) break;
        n += r;
    }
    char extra;
    if (read(fd, &extra, 1) != 0 || n != s->st_size) goto fail;
    return close(fd) == 0 ? n : -2;
fail:
    close(fd);
    return -2;
}

int shx_read(const char *name, char *data, int capacity)
{
    struct stat s;
    return load(name, data, capacity, &s);
}

int shx_remove(const char *name)
{
    return unlink(name) == 0 || errno == ENOENT ? 0 : -1;
}

// old_len == -2 is a private snapshot. Only the lock holder writes it.
// For an existing document, independent writers must stay quiescent
// between the final check and rename. New files use no-replace.
int shx_write(const char *name, const char *data, int len,
              const char *old, int old_len)
{
    char *tmp;
    if (asprintf(&tmp, "%s.shx-XXXXXX", name) < 0) return -1;
    int fd = mkstemp(tmp);
    int result = -1;
    if (fd < 0) {
        free(tmp);
        return -1;
    }
    while (len) {
        ssize_t n = write(fd, data, len);
        if (n <= 0) goto done;
        data += n;
        len -= n;
    }
    if (old_len >= 0) {
        struct stat s;
        char *buf = malloc((size_t)old_len + 1);
        if (!buf) goto done;
        int same = load(name, buf, old_len, &s) == old_len
                && !memcmp(buf, old, old_len);
        free(buf);
        if (!same) {
            result = -2;
            goto done;
        }
        if (s.st_uid != geteuid() || access(name, W_OK)
            || fchown(fd, s.st_uid, s.st_gid) || fchmod(fd, s.st_mode & 0777))
            goto done;
    }
    if (fsync(fd)) goto done;
    int rc = close(fd);
    fd = -1;
    if (rc) goto done;
    if (old_len == -1) {
        if (renameat2(AT_FDCWD, tmp, AT_FDCWD, name, RENAME_NOREPLACE))
            result = errno == EEXIST ? -2 : -1;
        else result = 0;
    } else result = rename(tmp, name);
done:
    if (fd >= 0) close(fd);
    if (result) unlink(tmp);
    free(tmp);
    return result;
}
