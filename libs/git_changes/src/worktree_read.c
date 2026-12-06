// Open a repository-relative file without following any component as a link.
// A final symlink is inspected with readlinkat, never opened.
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

int gc_open_entry(const char *root, const char *path, char *link_bytes,
                  size_t capacity, int *link_length) {
    int parent = open(root, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (parent < 0) return -1;
    char *copy = strdup(path);
    *link_length = -1;
    int result = -1;
    if (!copy) goto done;
    for (char *part = copy;;) {
        char *slash = strchr(part, '/');
        if (slash) *slash = 0;
        if (!*part || !strcmp(part, ".") || !strcmp(part, "..") ||
            !strcmp(part, ".git")) { errno = EINVAL; break; }
        if (!slash) {
            result = openat(parent, part, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
            if (result < 0 && errno == ELOOP) {
                ssize_t n = readlinkat(parent, part, link_bytes, capacity);
                if (n >= 0 && (size_t)n < capacity) *link_length = (int)n;
                else if (n >= 0) errno = ENAMETOOLONG;
            } else if (result >= 0) {
                struct stat st;
                if (fstat(result, &st) < 0 || !S_ISREG(st.st_mode)) {
                    close(result);
                    result = -1;
                    errno = EINVAL;
                }
            }
            break;
        }
        int next = openat(parent, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        if (next < 0) break;
        close(parent);
        parent = next;
        part = slash + 1;
    }
done: {
        int saved = errno;
        free(copy);
        close(parent);
        errno = saved;
    }
    return result;
}
