#define _GNU_SOURCE
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

/* Borrow the packed strings only during posix_spawnp. Count and validate
   boundaries before handing any pointer to libc. */
static int unpack(char *bytes, int length, char *program, char ***items)
{
    size_t count = program ? 1 : 0;
    if (length < 0 || (length && bytes[length - 1])) return EINVAL;
    for (int i = 0; i < length; ++i) count += !bytes[i];
    char **v = calloc(count + 1, sizeof *v);
    if (!v) return ENOMEM;
    size_t next = 0;
    if (program) v[next++] = program;
    for (int i = 0; i < length; ) {
        char *entry = bytes + i;
        if (!program && (*entry == '=' || !strchr(entry, '='))) {
            free(v);
            return EINVAL;
        }
        v[next++] = entry;
        i += (int)strlen(entry) + 1;
    }
    *items = v;
    return 0;
}

void host_spawn(const char *program, int plen, char *args, int alen,
                char *env, int elen, const char *directory, int dlen,
                int in, int out, int err, int group, int *pid, int *error)
{
    char exe[PATH_MAX], cwd[PATH_MAX];
    char **argv = NULL, **envp = NULL;
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attr;
    *pid = 0;
    if (plen >= PATH_MAX || dlen >= PATH_MAX) {
        *error = ENAMETOOLONG;
        return;
    }
    memcpy(exe, program, plen);
    exe[plen] = 0;
    if (dlen) memcpy(cwd, directory, dlen);
    cwd[dlen] = 0;
    int rc = unpack(args, alen, exe, &argv);
    if (rc) goto done;
    if (elen >= 0 && (rc = unpack(env, elen, NULL, &envp))) goto done;
    if ((rc = posix_spawn_file_actions_init(&actions))) goto done;
    if ((rc = posix_spawnattr_init(&attr))) goto destroy_actions;
    if (dlen) rc = posix_spawn_file_actions_addchdir_np(&actions, cwd);
    const int redirect[] = {in, out, err};
    for (int i = 0; i < 3 && !rc; ++i) {
        if (redirect[i] >= 0)
            rc = posix_spawn_file_actions_adddup2(&actions, redirect[i], i);
    }
    if (!rc) rc = posix_spawn_file_actions_addclosefrom_np(&actions, 3);
    if (!rc && group) rc = posix_spawnattr_setpgroup(&attr, 0);
    if (!rc && group) rc = posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    if (!rc) {
        pid_t child;
        rc = posix_spawnp(&child, exe, &actions, &attr, argv, envp ? envp : environ);
        if (!rc) *pid = child;
    }
    posix_spawnattr_destroy(&attr);
destroy_actions:
    posix_spawn_file_actions_destroy(&actions);
done:
    free(argv);
    free(envp);
    *error = rc;
}

void host_kill(int pid, int group, int *error)
{
    if (pid <= 1) { *error = EINVAL; return; }
    *error = kill(group ? -pid : pid, SIGKILL) == 0 ? 0 : errno;
}

void host_wait(int pid, int blocking, int *state, int *code)
{
    int status;
    pid_t r;
    *code = 0;
    do {
        r = waitpid(pid, &status, blocking ? 0 : WNOHANG);
    } while ((r < 0 && errno == EINTR) ||
             (blocking && r > 0 && WIFSTOPPED(status)));
    if (r == 0) *state = 0;
    else if (r < 0) *state = 3;
    else if (WIFEXITED(status)) {
        *state = 1;
        *code = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        *state = 2;
        *code = WTERMSIG(status);
    } else {
        /* A traced stop does not reap a child. */
        *state = 0;
    }
}
