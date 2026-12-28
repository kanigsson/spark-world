/* Use a real job handle without JOB_OBJECT_TERMINATE. Include the backend
   here so the test can narrow its private handle after process creation. */
#include "../src/run-win.c"
#include <assert.h>

int main(void)
{
    int count, wide, ok;
    runner_init(&count, &wide);
    runner_open_status(&ok);
    assert(ok);
    runner_watch(0, &ok);
    assert(ok);

    static const wchar_t command[32767] = L"cmd.exe /d /c exit 37";
    runner_launch(command, 0, 0, &ok);
    assert(ok);
    runner_started();
    observation seen;
    runner_poll(5000, &seen);
    assert(seen.kind == EXIT_STATUS && seen.code == 37);

    HANDLE self = GetCurrentProcess(), restricted;
    assert(DuplicateHandle(self, job, self, &restricted, JOB_OBJECT_QUERY,
                           FALSE, 0));
    CloseHandle(job);
    job = restricted;
    runner_stop();
    assert(!job);  /* KILL_ON_JOB_CLOSE fallback */
    cleanup final;
    runner_reap(&final);
    assert(final.state == REAP_FAILED && runner_life() == IDLE);
    runner_finish(&(answer){ ERROR_RUNNER, 0, final.cpu }, &ok);
    assert(ok);
    puts("PASS: Windows job termination failure");
    return 0;
}
