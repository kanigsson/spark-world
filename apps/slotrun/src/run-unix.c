#ifndef _WIN32
#define _GNU_SOURCE
#include "run.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <sys/select.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/prctl.h>
#endif

static pid_t owner, child;
static bool locked, stopped, cpu_limited;
static int permit = -1, failure;
static struct timespec start;
static sigset_t original, waiting;
static volatile sig_atomic_t interrupted;

static void notify(int sig)
{
    if (sig == SIGINT || sig == SIGTERM || sig == SIGHUP)
        interrupted = 1;
}

void runner_watch(uint32_t pid, int *ok)
{
    *ok = 0;
    owner = (pid_t)pid;
    /* Block between the waitid check and pselect to avoid losing a wakeup.
       An inherited SIG_IGN for SIGCHLD must not auto-reap the leader. */
    int signals[] = { SIGCHLD, SIGINT, SIGTERM, SIGHUP, SIGUSR1 };
    sigset_t blocked;
    sigemptyset(&blocked);
    struct sigaction action = { .sa_handler = notify, .sa_flags = SA_NOCLDSTOP };
    sigemptyset(&action.sa_mask);
    for (size_t i = 0; i < sizeof(signals) / sizeof(signals[0]); i++) {
        if (sigaction(signals[i], &action, NULL) < 0) {
            perror("installing signal handler");
            return;
        }
        sigaddset(&blocked, signals[i]);
    }
    if (sigprocmask(SIG_BLOCK, &blocked, &original) < 0) {
        perror("blocking signals");
        return;
    }
    waiting = original;
    for (size_t i = 0; i < sizeof(signals) / sizeof(signals[0]); i++)
        sigdelset(&waiting, signals[i]);
#ifdef __linux__
    if (owner && prctl(PR_SET_PDEATHSIG, SIGUSR1) < 0) {
        perror("watching caller");
        return;
    }
#endif
    *ok = 1;
}

void runner_check(enum client_state *state)
{
    if (owner && getppid() != owner)
        *state = LOST;
    else if (interrupted || (files.cancel && access(args[files.cancel], F_OK) == 0))
        *state = CANCELLED;
    else
        *state = ALIVE;
}

void runner_pause(int ms)
{
    struct timespec delay = { ms / 1000, (ms % 1000) * 1000000L };
    pselect(0, NULL, NULL, NULL, &delay, &waiting);
}

void runner_open_pool(uint32_t *first, uint32_t *slots, int *ok)
{
    struct stat st;
    *first = getpid();
    *slots = 0;
    *ok = 0;
    permit = open(args[files.pool], O_RDWR | O_CLOEXEC | O_NONBLOCK);
    if (permit < 0) {
        perror("opening pool");
        return;
    }
    if (fstat(permit, &st) < 0 || !S_ISREG(st.st_mode)
        || st.st_size < 1 || st.st_size > UINT32_MAX) {
        fputs("pool must be a regular file of 1..4294967295 bytes\n", stderr);
        close(permit);
        permit = -1;
        return;
    }
    *slots = st.st_size;
    *ok = 1;
}

void runner_try_lock(uint32_t slot, enum attempt *result)
{
    struct flock lock = { .l_type = F_WRLCK, .l_whence = SEEK_SET,
                          .l_start = slot, .l_len = 1 };
    if (fcntl(permit, F_SETLK, &lock) == 0) {
        locked = true;
        *result = ACQUIRED;
    } else if (errno == EAGAIN || errno == EACCES || errno == EINTR)
        *result = BUSY;
    else {
        perror("locking pool");
        *result = FAILED;
    }
}

void runner_release(void)
{
    if (permit >= 0)
        close(permit);
    permit = -1;
    locked = false;
}

/* Distinguish setup and exec errors from a command exiting with code 125.
   The pipe closes on exec. The parent reads it only after reaping. */
static void fail(int fd, const char *what)
{
    /* A broken stderr pipe can deliver SIGPIPE during perror. Send the
       launch failure first, preserving errno for the diagnostic. */
    int error = errno;
    if (write(fd, "!", 1) < 0)
        perror("reporting launch failure");
    errno = error;
    perror(what);
    _exit(125);
}

static void apply_limit(int fd, int resource, rlim_t bound)
{
    struct rlimit limit;
    if (getrlimit(resource, &limit) < 0)
        fail(fd, "reading resource limit");
    if (limit.rlim_max < bound)
        bound = limit.rlim_max;
    limit.rlim_cur = bound;
    /* Give SIGXCPU a chance to identify CPU exhaustion before SIGKILL. */
    limit.rlim_max = bound + (resource == RLIMIT_CPU && bound < limit.rlim_max);
    if (setrlimit(resource, &limit) < 0)
        fail(fd, "setting resource limit");
}

static void execute(pid_t runner, uint32_t cpu, uint64_t bytes, int fd)
{
    if (setpgid(0, 0) < 0 || sigprocmask(SIG_SETMASK, &original, NULL) < 0)
        fail(fd, "setting child process state");
#ifdef __linux__
    if (prctl(PR_SET_PDEATHSIG, SIGKILL) < 0)
        fail(fd, "watching supervisor");
#endif
    if (getppid() != runner)
        _exit(125);
    if (files.input) {
        int in = open(args[files.input], O_RDONLY);
        if (in < 0 || dup2(in, STDIN_FILENO) < 0)
            fail(fd, "opening input");
        if (in > STDERR_FILENO)
            close(in);
    }
    if (files.output) {
        int out = open(args[files.output], O_WRONLY | O_CREAT | O_EXCL, 0600);
        if (out < 0 || dup2(out, STDOUT_FILENO) < 0 || dup2(out, STDERR_FILENO) < 0)
            fail(fd, "creating output");
        if (out > STDERR_FILENO)
            close(out);
    }
    if (cpu)
        apply_limit(fd, RLIMIT_CPU, cpu);
    if (bytes)
        apply_limit(fd, RLIMIT_AS, bytes);
    if (cpu || bytes)
        apply_limit(fd, RLIMIT_CORE, 0);
    execvp(args[files.command], args + files.command);
    fail(fd, "executing command");
}

void runner_launch(const uint16_t *command, uint32_t cpu, uint64_t bytes, int *ok)
{
    (void)command;
    *ok = 0;
    if ((rlim_t)bytes != bytes) {
        fputs("memory limit out of range\n", stderr);
        return;
    }
#ifdef __linux__
    if (prctl(PR_SET_CHILD_SUBREAPER, 1) < 0) {
        perror("configuring supervisor");
        return;
    }
#endif
    cpu_limited = cpu != 0;
    int pipefd[2];
    if (pipe(pipefd) < 0) {
        perror("creating launch pipe");
        return;
    }
    if (fcntl(pipefd[1], F_SETFD, FD_CLOEXEC) < 0 ||
        clock_gettime(CLOCK_MONOTONIC, &start) < 0) {
        perror("preparing launch");
        goto close_pipe;
    }
    pid_t runner = getpid();
    child = fork();
    if (child < 0) {
        perror("forking command");
        goto close_pipe;
    }
    if (child == 0) {
        close(pipefd[0]);
        if (status)
            close(fileno(status));
        execute(runner, cpu, bytes, pipefd[1]);
    }
    close(pipefd[1]);
    failure = pipefd[0];
    if (setpgid(child, child) < 0 && errno != EACCES && errno != ESRCH)
        kill(child, SIGKILL);
    *ok = 1;
    return;

close_pipe:
    close(pipefd[0]);
    close(pipefd[1]);
}

uint64_t runner_elapsed(void)
{
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return ((int64_t)(now.tv_sec - start.tv_sec) * 1000000000
            + now.tv_nsec - start.tv_nsec) / 1000000;
}

void runner_poll(int ms, int *done, answer *result)
{
    /* SIGCHLD is blocked from before fork until pselect. Even if the
       child has already exited, the pending signal wakes the first wait.
       Observe exit before the caller considers cancellation or timeout. */
#ifndef __linux__
    if (owner && ms > 20)
        ms = 20;
#endif
    if (ms)
        runner_pause(ms);

    siginfo_t info = { 0 };
    *done = 1;
    while (waitid(P_PID, child, &info, WEXITED | WNOWAIT | WNOHANG) < 0) {
        if (errno != EINTR) {
            perror("waiting for command");
            return;
        }
    }
    if (!info.si_pid) {
        *done = 0;
        return;
    }
    result->code = info.si_status;
    if (info.si_code == CLD_EXITED)
        result->reason = EXITED;
    else if (cpu_limited && info.si_status == SIGXCPU)
        result->reason = CPU_LIMIT;
    else
        result->reason = SIGNALED;
}

void runner_stop(void)
{
    /* WNOWAIT reserves the child's PID until reap. Target the original
       group and the child itself. It may have joined another group,
       including our own, which we must never signal as a whole. */
    kill(-child, SIGKILL);
    kill(child, SIGKILL);
    stopped = true;
}

void runner_reap(answer *result)
{
    struct rusage usage;
    while (wait4(child, NULL, 0, &usage) < 0) {
        if (errno != EINTR) {
            perror("reaping command");
            *result = (answer){ ERROR_RUNNER, 0, 0 };
            goto cleanup;
        }
    }
#ifdef __linux__
    while (waitpid(-child, NULL, 0) >= 0 || errno == EINTR)
        ;
#endif
    char marker;
    if (read(failure, &marker, 1) != 0)
        *result = (answer){ ERROR_RUNNER, 0, 0 };
    result->cpu = usage.ru_utime.tv_sec + usage.ru_utime.tv_usec / 1e6
                + usage.ru_stime.tv_sec + usage.ru_stime.tv_usec / 1e6;

cleanup:
    close(failure);
    child = 0;
    stopped = false;
}

/* Observations for assertion-enabled builds. */
enum pool_state runner_permit(void)
{
    return permit < 0 ? CLOSED : locked ? LOCKED : SEARCHING;
}

enum process_state runner_life(void)
{
    return child <= 0 ? IDLE : stopped ? STOP_REQUESTED : ACTIVE;
}
#endif
