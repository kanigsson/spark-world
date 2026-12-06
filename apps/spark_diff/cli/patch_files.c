// POSIX filesystem boundary for spark-patch --directory. All path traversal
// below the selected directory is relative to open, non-symlink directories.
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
int sp_stale_error(int err) {
#ifdef ESTALE
    if (err == ESTALE) return 1;
#endif
    return err == ENOENT || err == ENOTDIR;
}
#ifdef _WIN32
// Keep the single-file tools available on systems without openat and flock.
// Directory mode fails at open, before the other operations are reachable.
#include <stddef.h>
struct tree;
int sp_open_tree(const char *name, struct tree **out) { (void)name; *out = NULL; return ENOSYS; }
int sp_inspect(struct tree *t, const char *p, int a, int o, int n, int *fd) {
    (void)t; (void)p; (void)a; (void)o; (void)n; (void)fd;
    return ENOSYS;
}
int sp_save_result(struct tree *t, const char *p, size_t n) {
    (void)t; (void)p; (void)n; return ENOSYS;
}
int sp_publish(struct tree *t, const char **name) { (void)t; (void)name; return ENOSYS; }
int sp_close_tree(struct tree *t, int success) { (void)t; (void)success; return ENOSYS; }
#else
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

enum { MODIFY, CREATE, DELETE_FILE }; // Git_Patches.File_Action'Pos

struct change {
    struct change *next;
    char *path, *leaf;
    int action, parent, old_mode, new_mode, backed_up;
    struct stat original;
    char staged[32], backup[32];
    char *bytes;
    size_t length;
};

struct directory {
    struct directory *next;
    int parent;
    char name[];
};

struct tree {
    int root, stage;
    char scratch[64];
    struct change *files;
    struct directory *created;
    unsigned count;
    int retain_backups;
};

int sp_open_tree(const char *name, struct tree **out) {
    *out = NULL;
    struct tree *t = calloc(1, sizeof *t);
    if (!t) return ENOMEM;
    t->stage = -1;
    t->root = open(name, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (t->root < 0 || flock(t->root, LOCK_EX | LOCK_NB) < 0) {
        int err = errno;
        if (t->root >= 0) close(t->root);
        free(t);
        return err;
    }
    *out = t;
    return 0;
}

static int make_parent(struct tree *t, int parent, const char *name) {
    struct directory *d = malloc(sizeof *d + strlen(name) + 1);
    if (!d) return -1;
    d->parent = dup(parent);
    if (d->parent < 0 || mkdirat(parent, name, 0777) < 0) {
        int err = errno;
        if (d->parent >= 0) close(d->parent);
        free(d);
        errno = err;
        return -1;
    }
    strcpy(d->name, name);
    d->next = t->created;
    t->created = d;
    return 0;
}

static int open_parent(struct tree *t, const char *path, int create) {
    char *copy = strdup(path);
    if (!copy) return -1;
    int fd = dup(t->root);
    char *start = copy, *slash;
    while (fd >= 0 && (slash = strchr(start, '/'))) {
        *slash = 0;
        int flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;
        int child = openat(fd, start, flags);
        if (child < 0 && errno == ENOENT && create &&
            make_parent(t, fd, start) == 0)
            child = openat(fd, start, flags);
        int err = errno;
        close(fd);
        fd = child;
        errno = err;
        start = slash + 1;
    }
    free(copy);
    return fd;
}

// Negative errno denotes a path or mode precondition failure. Positive
// errno denotes an I/O failure, which the CLI reports separately.
static int inspect_error(int err) {
    return err == ENOENT || err == EEXIST || err == ENOTDIR ||
           err == ELOOP || err == EINVAL ? -err : err;
}

// The caller rejects duplicate normalized paths before inspection.
int sp_inspect(struct tree *t, const char *path, int action, int old_mode,
               int new_mode, int *input) {
    *input = -1;
    struct change *c = calloc(1, sizeof *c);
    if (!c) return ENOMEM;
    c->parent = -1;
    c->next = t->files;
    t->files = c;
    c->path = strdup(path);
    if (!c->path) return ENOMEM;
    c->leaf = strrchr(c->path, '/');
    c->leaf = c->leaf ? c->leaf + 1 : c->path;
    c->action = action;
    c->old_mode = old_mode;
    c->new_mode = new_mode;
    snprintf(c->staged, sizeof c->staged, "new-%u", t->count);
    snprintf(c->backup, sizeof c->backup, "old-%u", t->count++);
    int parent = open_parent(t, path, 0);
    if (parent < 0) return action == CREATE && errno == ENOENT ? 0 : inspect_error(errno);
    int err = 0;
    struct stat st;
    if (fstatat(parent, c->leaf, &st, AT_SYMLINK_NOFOLLOW) < 0)
        err = action == CREATE && errno == ENOENT ? 0 : errno;
    else if (action == CREATE) err = EEXIST;
    else if (!S_ISREG(st.st_mode)) err = EINVAL;
    else {
        *input = openat(parent, c->leaf, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
        if (*input < 0 || fstat(*input, &c->original) < 0) err = errno;
        else if (!S_ISREG(c->original.st_mode) ||
                 (old_mode && ((old_mode ^ c->original.st_mode) & S_IXUSR)))
            err = EINVAL;
    }
    close(parent);
    if (err && *input >= 0) { close(*input); *input = -1; }
    return inspect_error(err);
}

int sp_save_result(struct tree *t, const char *bytes, size_t len) {
    if (len) {
        t->files->bytes = malloc(len);
        if (!t->files->bytes) return ENOMEM;
        memcpy(t->files->bytes, bytes, len);
        t->files->length = len;
    }
    return 0;
}

static int stage_result(struct tree *t, struct change *c) {
    mode_t mode = c->new_mode & 0111 ? 0777 : 0666;
    int fd = openat(t->stage, c->staged, O_WRONLY | O_CREAT | O_EXCL, mode);
    if (fd < 0) return errno;
    int err = 0;
    if (c->action == MODIFY) {
        mode = c->original.st_mode & 0777;
        if (c->new_mode != c->old_mode)
            mode = c->new_mode & 0111 ? mode | ((mode & 0444) >> 2) : mode & ~0111;
        if (fchmod(fd, mode) < 0) err = errno;
    }
    size_t pos = 0;
    while (!err && pos < c->length) {
        ssize_t n = write(fd, c->bytes + pos, c->length - pos);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) err = n < 0 ? errno : EIO;
        else pos += (size_t)n;
    }
    if (close(fd) < 0 && !err) err = errno;
    return err;
}

static int prepare(struct tree *t, struct change *c) {
    c->parent = open_parent(t, c->path, c->action == CREATE);
    if (c->parent < 0) return errno;
    struct stat st;
    if (c->action == CREATE) {
        if (!fstatat(c->parent, c->leaf, &st, AT_SYMLINK_NOFOLLOW)) return EEXIST;
        if (errno != ENOENT) return errno;
    } else {
        if (fstatat(c->parent, c->leaf, &st, AT_SYMLINK_NOFOLLOW) < 0) return errno;
        struct stat *s = &c->original;
#ifdef __APPLE__
        struct timespec before = s->st_mtimespec, now = st.st_mtimespec;
#else
        struct timespec before = s->st_mtim, now = st.st_mtim;
#endif
        if (st.st_ino != s->st_ino || st.st_dev != s->st_dev ||
            st.st_mode != s->st_mode || st.st_size != s->st_size ||
            now.tv_sec != before.tv_sec || now.tv_nsec != before.tv_nsec) return ESTALE;
        if (linkat(c->parent, c->leaf, t->stage, c->backup, 0) < 0) return errno;
        c->backed_up = 1;
    }
    return c->action == DELETE_FILE ? 0 : stage_result(t, c);
}

// All hunk results are already in memory. Prepare every file and backup
// before installing the first result. A same-filesystem rename is atomic
// per file. An ordinary publication error rolls back earlier installations.
int sp_publish(struct tree *t, const char **failed) {
    if (!t->files) return 0;
    for (unsigned i = 0;; i++) {
        snprintf(t->scratch, sizeof t->scratch, ".spark-patch-%ld-%u", (long)getpid(), i);
        if (!mkdirat(t->root, t->scratch, 0700)) break;
        if (errno != EEXIST) { t->scratch[0] = 0; return errno; }
    }
    t->stage = openat(t->root, t->scratch, O_RDONLY | O_DIRECTORY | O_NOFOLLOW);
    if (t->stage < 0) return errno;
    for (struct change *c = t->files; c; c = c->next) {
        *failed = c->path;
        int err = prepare(t, c);
        if (err) return err;
    }
    for (struct change *c = t->files; c; c = c->next) {
        *failed = c->path;
        int rc;
        if (c->action == DELETE_FILE) rc = unlinkat(c->parent, c->leaf, 0);
        else if (c->action == CREATE)
            rc = linkat(t->stage, c->staged, c->parent, c->leaf, 0);
        else rc = renameat(t->stage, c->staged, c->parent, c->leaf);
        if (rc < 0) {
            int err = errno;
            for (struct change *p = t->files; p != c; p = p->next) {
                int undo = p->backed_up ?
                    renameat(t->stage, p->backup, p->parent, p->leaf) :
                    unlinkat(p->parent, p->leaf, 0);
                if (undo < 0) {
                    t->retain_backups = 1;
                    if (p->backed_up)
                        fprintf(stderr, "spark-patch: original of %s retained at %s/%s\n",
                                p->path, t->scratch, p->backup);
                    else
                        fprintf(stderr, "spark-patch: could not remove creation %s\n", p->path);
                }
            }
            if (t->retain_backups) {
                fprintf(stderr, "spark-patch: rollback failed; backups retained in %s\n", t->scratch);
            }
            return err;
        }
    }
    return 0;
}

int sp_close_tree(struct tree *t, int success) {
    int err = 0;
    while (t->files) {
        struct change *c = t->files;
        t->files = c->next;
        if (t->stage >= 0 && !t->retain_backups) {
            if (unlinkat(t->stage, c->staged, 0) < 0 && errno != ENOENT) err = errno;
            if (c->backed_up && unlinkat(t->stage, c->backup, 0) < 0 && errno != ENOENT)
                err = errno;
        }
        if (c->parent >= 0) close(c->parent);
        free(c->bytes);
        free(c->path);
        free(c);
    }
    while (t->created) {
        struct directory *d = t->created;
        t->created = d->next;
        if (!success && unlinkat(d->parent, d->name, AT_REMOVEDIR) < 0) err = errno;
        close(d->parent);
        free(d);
    }
    if (t->stage >= 0) close(t->stage);
    if (!t->retain_backups && t->scratch[0] && unlinkat(t->root, t->scratch, AT_REMOVEDIR) < 0)
        err = errno;
    close(t->root);
    free(t);
    return err;
}
#endif
