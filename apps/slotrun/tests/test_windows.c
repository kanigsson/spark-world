/* Restrict the backend's private handles after launching a real command.
   Each fault is followed by a normal run in the same process. */
#include "../src/run-win.c"
#include <assert.h>
#include <string.h>

enum scenario {
    NORMAL, DENY_STOP, DENY_LIVE_STOP, DENY_QUERY, DENY_WAIT, DENY_TIMES,
    DENY_JOB_CLOSE, DENY_PROCESS_CLOSE
};

static void restrict_access(HANDLE *handle, DWORD access)
{
    HANDLE self = GetCurrentProcess(), restricted;
    assert(DuplicateHandle(self, *handle, self, &restricted, access, FALSE, 0));
    assert(CloseHandle(*handle));
    *handle = restricted;
}

static void trial(enum scenario fault)
{
    int ok;
    runner_open_status(&ok);
    assert(ok);
    static const wchar_t command[32767] = L"cmd.exe /d /c exit 37";
    static const wchar_t sleeper[32767] = L"test_windows.exe sleep";
    bool live = fault == DENY_LIVE_STOP;
    bool deny_stop = live || fault == DENY_STOP;
    enum launch_result spawn;
    runner_launch(live ? sleeper : command, 0, 0, &spawn);
    assert(spawn == LAUNCHED && runner_life() == ACTIVE);
    runner_started();
    observation seen;
    runner_poll(live ? 100 : 5000, &seen);
    if (live)
        assert(seen.kind == PENDING);
    else
        assert(seen.kind == EXIT_STATUS && seen.code == 37);

    if (deny_stop)
        restrict_access(&job, JOB_OBJECT_QUERY);
    if (fault == DENY_QUERY)
        restrict_access(&job, JOB_OBJECT_TERMINATE);
    enum termination stop;
    runner_stop(WINDOWS_JOB, &stop);
    assert(runner_life() == STOP_REQUESTED);
    if (deny_stop)
        assert(stop == STOP_FAILED && !job);
    else {
        assert(stop == STOP_SENT);
        enum drain_result drain;
        do {
            runner_drain_step(&drain);
            assert(runner_life() == STOP_REQUESTED);
        } while (drain == MORE || drain == INTERRUPTED);
        assert(drain == (fault == DENY_QUERY ? DRAIN_FAILED : DRAINED));
    }

    if (fault == DENY_WAIT)
        restrict_access(&process, PROCESS_QUERY_LIMITED_INFORMATION);
    if (fault == DENY_TIMES)
        restrict_access(&process, SYNCHRONIZE);

    /* The backend clears its handle even when CloseHandle fails. Keep
       the protected handle so the test can remove protection and close it. */
    HANDLE held = fault == DENY_JOB_CLOSE ? job :
                  fault == DENY_PROCESS_CLOSE ? process : NULL;
    if (held)
        assert(SetHandleInformation(held, HANDLE_FLAG_PROTECT_FROM_CLOSE,
                                    HANDLE_FLAG_PROTECT_FROM_CLOSE));

    enum leader_result leader;
    double cpu;
    runner_wait_leader(&leader, &cpu);
    assert(runner_life() == WAITED && cpu >= 0);
    bool leader_failed = fault == DENY_WAIT || fault == DENY_TIMES ||
                         fault == DENY_JOB_CLOSE;
    assert(leader == (leader_failed ? LEADER_FAILED : LEADER_REAPED));
    if (live) {
        /* Kill-on-close must stop the child before its voluntary exit. */
        DWORD code;
        assert(GetExitCodeProcess(process, &code));
        assert(code != STILL_ACTIVE && code != 37);
    }

    enum release_result release;
    runner_release_child(leader, &release);
    assert(release == (fault == DENY_PROCESS_CLOSE ? RELEASE_FAILED : RELEASED));
    assert(runner_life() == IDLE);
    if (held) {
        assert(SetHandleInformation(held, HANDLE_FLAG_PROTECT_FROM_CLOSE, 0));
        assert(CloseHandle(held));
    }
    answer result = fault == NORMAL ? (answer){ EXITED, 37, cpu }
                                    : (answer){ ERROR_RUNNER, 0, cpu };
    runner_finish(&result, &ok);
    assert(ok);
}

int main(int argc, char **argv)
{
    if (argc == 2 && !strcmp(argv[1], "sleep")) {
        Sleep(8000);
        return 37;
    }
    int count, ok;
    enum platform host;
    runner_init(&count, &host);
    assert(host == WINDOWS_HOST);
    runner_watch(0, &ok);
    assert(ok);

    trial(NORMAL);
    for (int fault = DENY_STOP; fault <= DENY_PROCESS_CLOSE; ++fault) {
        trial(fault);
        trial(NORMAL);
    }
    puts("PASS: Windows cleanup failures and recovery");
    return 0;
}
