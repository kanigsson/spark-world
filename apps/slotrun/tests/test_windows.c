/* Use a real job handle without JOB_OBJECT_TERMINATE. Include the backend
   here so the test can narrow its private handle after process creation. */
#include "../src/run-win.c"
#include <assert.h>

int main(void)
{
    int count, ok;
    enum platform host;
    runner_init(&count, &host);
    assert(host == WINDOWS_HOST);
    runner_open_status(&ok);
    assert(ok);
    runner_watch(0, &ok);
    assert(ok);

    static const wchar_t command[32767] = L"cmd.exe /d /c exit 37";
    enum launch_result spawn;
    runner_launch(command, 0, 0, &spawn);
    assert(spawn == LAUNCHED);
    runner_started();
    observation seen;
    runner_poll(5000, &seen);
    assert(seen.kind == EXIT_STATUS && seen.code == 37);

    HANDLE self = GetCurrentProcess(), restricted;
    assert(DuplicateHandle(self, job, self, &restricted, JOB_OBJECT_QUERY,
                           FALSE, 0));
    CloseHandle(job);
    job = restricted;
    enum termination stop;
    runner_stop(WINDOWS_JOB, &stop);
    assert(stop == STOP_FAILED && !job);  /* KILL_ON_JOB_CLOSE fallback */
    enum leader_result leader;
    enum release_result release;
    double cpu;
    runner_wait_leader(&leader, &cpu);
    assert(leader == LEADER_REAPED);
    runner_release_child(leader, &release);
    assert(release == RELEASED && runner_life() == IDLE);
    runner_finish(&(answer){ ERROR_RUNNER, 0, cpu }, &ok);
    assert(ok);
    puts("PASS: Windows job termination failure");
    return 0;
}
