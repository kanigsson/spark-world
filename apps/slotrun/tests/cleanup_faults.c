/* Linked only into the Linux fault-test CLI. Use real commands so the
   injected errors go through the SPARK cleanup and reporting paths. */
#include <errno.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>

static int inject(const char *name)
{
    const char *fault = getenv("SLOTRUN_FAULT");
    return fault && !strcmp(fault, name);
}

int __real_setpgid(pid_t pid, pid_t group);
int __wrap_setpgid(pid_t pid, pid_t group)
{
    if (pid > 0 && inject("setup")) {
        errno = EPERM;
        return -1;
    }
    return __real_setpgid(pid, group);
}

int __real_kill(pid_t pid, int sig);
int __wrap_kill(pid_t pid, int sig)
{
    if (sig == SIGKILL && inject(pid < 0 ? "group" : "leader")) {
        errno = EPERM;
        return -1;
    }
    if (sig == SIGKILL && pid < 0 && inject("absent")) {
        errno = ESRCH;
        return -1;
    }
    return __real_kill(pid, sig);
}

pid_t __real_waitpid(pid_t pid, int *status, int flags);
pid_t __wrap_waitpid(pid_t pid, int *status, int flags)
{
    if (pid < 0 && inject("drain")) {
        /* Missing either the retry or the final error gives a false success. */
        static int interrupted;
        errno = interrupted++ ? EPERM : EINTR;
        return -1;
    }
    return __real_waitpid(pid, status, flags);
}
