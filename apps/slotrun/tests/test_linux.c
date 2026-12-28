/* Check the C postconditions across calls in one process. Running the CLI
   twice would hide stale globals and let the kernel close leaked pipes. */
#include "run.h"
#include <assert.h>
#include <dirent.h>
#include <errno.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static char pool[] = "obj/test-pool-XXXXXX";
static char *command[] = { "slotrun", pool, "/bin/true", NULL };
char **gnat_argv = command;
int gnat_argc = 3;

enum fault { NONE, SETUP, REAP };
static enum fault fault;

int __real_clock_gettime(clockid_t id, struct timespec *ts);
int __wrap_clock_gettime(clockid_t id, struct timespec *ts)
{
    if (fault != SETUP)
        return __real_clock_gettime(id, ts);
    /* The pipe is open, but the child does not exist yet. */
    errno = EIO;
    return -1;
}

pid_t __real_wait4(pid_t pid, int *status, int flags, struct rusage *usage);
pid_t __wrap_wait4(pid_t pid, int *status, int flags, struct rusage *usage)
{
    /* Reap the real child before simulating a missing wait result. */
    pid_t got = __real_wait4(pid, status, flags, usage);
    if (fault == REAP && got > 0) {
        errno = ECHILD;
        return -1;
    }
    return got;
}

static int descriptor_count(void)
{
    DIR *dir = opendir("/proc/self/fd");
    assert(dir);
    int count = 0;
    while (readdir(dir))
        ++count;
    closedir(dir);
    return count;
}

static void cycle(enum fault inject)
{
    fault = inject;
    int before = descriptor_count();
    int ok;
    observation seen;
    cleanup final;
    uint32_t first, slots;
    enum attempt lock;
    answer result = { ERROR_RUNNER, 0, 0 };

    runner_open_status(&ok);
    assert(ok);
    runner_open_pool(&first, &slots, &ok);
    assert(ok && slots == 1 && runner_permit() == SEARCHING);
    runner_try_lock(0, &lock);
    assert(lock == ACQUIRED && runner_permit() == LOCKED);

    static const uint16_t unused_windows_command[32767];
    runner_launch(unused_windows_command, 0, 0, &ok);
    assert(ok == (fault != SETUP));
    if (ok) {
        assert(runner_life() == ACTIVE);
        runner_started();
        runner_poll(3000, &seen);
        assert(seen.kind == EXIT_STATUS && seen.code == 0);
        runner_stop();
        assert(runner_life() == STOP_REQUESTED);
        runner_reap(&final);
        assert(final.state == (fault == REAP ? REAP_FAILED : COLLECTED));
    }
    assert(runner_life() == IDLE);
    runner_finish(&result, &ok);
    assert(ok);
    runner_release();
    assert(runner_permit() == CLOSED);
    assert(descriptor_count() == before);
}

int main(void)
{
    int fd = mkstemp(pool);
    if (fd < 0 || write(fd, "x", 1) != 1) {
        perror("creating test pool");
        return 1;
    }
    close(fd);
    int count, wide, ok;
    runner_init(&count, &wide);
    runner_configure(&(paths){ .pool = 1, .command = 2 });
    runner_watch(0, &ok);
    assert(ok);

    cycle(SETUP);
    cycle(NONE);
    cycle(REAP);
    cycle(NONE);
    unlink(pool);
    puts("PASS: Linux native lifecycle and descriptor checks");
    return 0;
}
