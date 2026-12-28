#ifdef _WIN32
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <ntstatus.h>
#include <stdlib.h>
#include "run.h"

static HANDLE owner, permit = INVALID_HANDLE_VALUE;
static OVERLAPPED slot;
static bool locked, stopped;
static HANDLE interrupt;
static ULONGLONG start;

static BOOL WINAPI control(DWORD type)
{
    if (type != CTRL_C_EVENT && type != CTRL_BREAK_EVENT)
        return FALSE;
    SetEvent(interrupt);
    return TRUE;
}

static void diagnose(const char *operation)
{
    fprintf(stderr, "%s: Windows error %lu\n", operation, GetLastError());
}

static bool parent_lost;

static bool watch_parent(unsigned long pid)
{
    owner = OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION,
                        FALSE, pid);
    if (!owner) {
        /* The caller can die before our first instruction. */
        parent_lost = GetLastError() == ERROR_INVALID_PARAMETER;
        return parent_lost;
    }
    FILETIME parent, self, unused[3];
    /* A reused pid belongs to a process younger than this runner. */
    if (!GetProcessTimes(owner, &parent, unused, unused + 1, unused + 2) ||
        !GetProcessTimes(GetCurrentProcess(), &self, unused, unused + 1, unused + 2))
        return false;
    parent_lost = CompareFileTime(&parent, &self) > 0;
    return true;
}

void runner_watch(uint32_t pid, int *ok)
{
    interrupt = CreateEventW(NULL, TRUE, FALSE, NULL);
    *ok = interrupt && SetConsoleCtrlHandler(control, TRUE) &&
        (!pid || watch_parent(pid));
    if (!*ok)
        diagnose("watching caller");
}

void runner_check(enum client_state *state)
{
    if (parent_lost || (owner && WaitForSingleObject(owner, 0) != WAIT_TIMEOUT))
        *state = LOST;
    else if (WaitForSingleObject(interrupt, 0) == WAIT_OBJECT_0 ||
             (files.cancel && GetFileAttributesW(args[files.cancel]) != INVALID_FILE_ATTRIBUTES))
        *state = CANCELLED;
    else
        *state = ALIVE;
}

void runner_pause(int ms)
{
    HANDLE waits[] = { interrupt, owner };
    WaitForMultipleObjects(owner ? 2 : 1, waits, FALSE, ms);
}

void runner_open_pool(uint32_t *first, uint32_t *slots, int *ok)
{
    permit = CreateFileW(args[files.pool], GENERIC_READ | GENERIC_WRITE,
                         FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                         NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    *first = GetCurrentProcessId();
    LARGE_INTEGER size;
    *ok = 0;
    *slots = 0;
    if (permit == INVALID_HANDLE_VALUE) {
        diagnose("opening pool");
        return;
    }
    if (!GetFileSizeEx(permit, &size) || size.QuadPart < 1 || size.QuadPart > UINT32_MAX) {
        fputs("pool must contain 1..4294967295 bytes\n", stderr);
        CloseHandle(permit);
        permit = INVALID_HANDLE_VALUE;
        return;
    }
    *slots = size.QuadPart;
    *ok = 1;
}

void runner_try_lock(uint32_t index, enum attempt *result)
{
    slot.Offset = index;
    if (LockFileEx(permit, LOCKFILE_EXCLUSIVE_LOCK | LOCKFILE_FAIL_IMMEDIATELY,
                   0, 1, 0, &slot)) {
        locked = true;
        *result = ACQUIRED;
    } else if (GetLastError() == ERROR_LOCK_VIOLATION)
        *result = BUSY;
    else {
        diagnose("locking command pool");
        *result = FAILED;
    }
}

void runner_release(void)
{
    if (locked)
        UnlockFileEx(permit, 0, 1, 0, &slot);
    if (permit != INVALID_HANDLE_VALUE)
        CloseHandle(permit);
    permit = INVALID_HANDLE_VALUE;
    locked = false;
}

static double seconds(FILETIME time)
{
    ULARGE_INTEGER value;
    value.LowPart = time.dwLowDateTime;
    value.HighPart = time.dwHighDateTime;
    return value.QuadPart / 1e7;
}

static bool process_cpu_time(HANDLE process, double *cpu)
{
    FILETIME start, end, kernel, user;
    if (!GetProcessTimes(process, &start, &end, &kernel, &user)) {
        diagnose("reading command CPU time");
        return false;
    }
    *cpu = seconds(kernel) + seconds(user);
    return true;
}

static HANDLE job, process;
static uint32_t limit;

static HANDLE stream(DWORD channel, DWORD access)
{
    HANDLE src = GetStdHandle(channel), dest;
    HANDLE self = GetCurrentProcess();
    if (src && src != INVALID_HANDLE_VALUE) {
        if (DuplicateHandle(self, src, self, &dest, 0, TRUE, DUPLICATE_SAME_ACCESS))
            return dest;
        /* Substitute NUL only for an absent or closed stream. */
        if (GetLastError() != ERROR_INVALID_HANDLE)
            return INVALID_HANDLE_VALUE;
    }
    SECURITY_ATTRIBUTES inherit = { sizeof(inherit), NULL, TRUE };
    return CreateFileW(L"NUL", access, FILE_SHARE_READ | FILE_SHARE_WRITE,
                       &inherit, OPEN_EXISTING, 0, NULL);
}

void runner_launch(const uint16_t *command, uint32_t cpu, uint64_t memory, int *ok)
{
    /* CreateProcessW requires a writable copy. */
    wchar_t line[32767];
    memcpy(line, command, sizeof(line));
    HANDLE input = INVALID_HANDLE_VALUE, output = INVALID_HANDLE_VALUE;
    HANDLE error = INVALID_HANDLE_VALUE;
    PROCESS_INFORMATION proc = { 0 };
    STARTUPINFOEXW startup = { .StartupInfo.cb = sizeof(startup) };
    bool attributes_ready = false;
    *ok = 0;
    limit = cpu;
    if ((SIZE_T)memory != memory) {
        fputs("command memory limit out of range\n", stderr);
        return;
    }
    job = CreateJobObjectW(NULL, NULL);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = { 0 };
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if (cpu) {
        limits.BasicLimitInformation.LimitFlags |= JOB_OBJECT_LIMIT_PROCESS_TIME;
        limits.BasicLimitInformation.PerProcessUserTimeLimit.QuadPart =
            10000000LL * cpu;
    }
    if (memory) {
        limits.BasicLimitInformation.LimitFlags |= JOB_OBJECT_LIMIT_PROCESS_MEMORY;
        limits.ProcessMemoryLimit = memory;
    }
    if (!job || !SetInformationJobObject(job, JobObjectExtendedLimitInformation,
                                         &limits, sizeof(limits))) {
        diagnose("configuring command job");
        goto cleanup;
    }

    SECURITY_ATTRIBUTES inherit = { sizeof(inherit), NULL, TRUE };
    input = files.input ?
        CreateFileW(args[files.input], GENERIC_READ, FILE_SHARE_READ,
                    &inherit, OPEN_EXISTING, 0, NULL) :
        stream(STD_INPUT_HANDLE, GENERIC_READ);
    if (input == INVALID_HANDLE_VALUE) {
        diagnose("opening command input");
        goto cleanup;
    }
    output = files.output ?
        CreateFileW(args[files.output], GENERIC_WRITE, FILE_SHARE_READ,
                    &inherit, CREATE_NEW, 0, NULL) :
        stream(STD_OUTPUT_HANDLE, GENERIC_WRITE);
    if (output == INVALID_HANDLE_VALUE) {
        diagnose("opening command output");
        goto cleanup;
    }
    error = files.output ? output : stream(STD_ERROR_HANDLE, GENERIC_WRITE);
    if (error == INVALID_HANDLE_VALUE) {
        diagnose("opening command stderr");
        goto cleanup;
    }
    startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
    startup.StartupInfo.hStdInput = input;
    startup.StartupInfo.hStdOutput = output;
    startup.StartupInfo.hStdError = error;
    SIZE_T bytes = 0;
    InitializeProcThreadAttributeList(NULL, 2, 0, &bytes);
    startup.lpAttributeList = malloc(bytes);
    HANDLE streams[] = { input, output, error };
    if (!startup.lpAttributeList ||
        !InitializeProcThreadAttributeList(startup.lpAttributeList, 2, 0, &bytes)) {
        diagnose("allocating command handle list");
        goto cleanup;
    }
    attributes_ready = true;
    /* Associate the job at creation, so even the death of the runner
       during CreateProcess cannot leave a suspended, unassigned process. */
    start = GetTickCount64();
    if (!UpdateProcThreadAttribute(startup.lpAttributeList, 0,
                                   PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
                                   streams, files.output ? 2 * sizeof(HANDLE) : sizeof(streams), NULL, NULL) ||
        !UpdateProcThreadAttribute(startup.lpAttributeList, 0,
                                   PROC_THREAD_ATTRIBUTE_JOB_LIST,
                                   &job, sizeof(job), NULL, NULL) ||
        !CreateProcessW(NULL, line, NULL, NULL, TRUE,
                        EXTENDED_STARTUPINFO_PRESENT,
                        NULL, NULL, &startup.StartupInfo, &proc)) {
        diagnose("starting command");
        goto cleanup;
    }
    CloseHandle(proc.hThread);
    process = proc.hProcess;
    *ok = 1;

cleanup:
    if (attributes_ready)
        DeleteProcThreadAttributeList(startup.lpAttributeList);
    free(startup.lpAttributeList);
    if (!*ok && job)
        CloseHandle(job);
    if (input != INVALID_HANDLE_VALUE)
        CloseHandle(input);
    if (error != INVALID_HANDLE_VALUE && error != output)
        CloseHandle(error);
    if (output != INVALID_HANDLE_VALUE)
        CloseHandle(output);
}

uint64_t runner_elapsed(void)
{
    return GetTickCount64() - start;
}

void runner_poll(int ms, int *done, answer *result)
{
    HANDLE waits[] = { process, interrupt, owner };
    /* Job time enforcement can be delayed. Sample CPU only if requested. */
    DWORD ready = WaitForMultipleObjects(owner ? 3 : 2, waits, FALSE,
                                         limit && ms > 10 ? 10 : ms);
    *done = 1;
    if (ready == WAIT_OBJECT_0) {
        DWORD code;
        if (!GetExitCodeProcess(process, &code)) {
            diagnose("reading command exit code");
            return;
        }
        result->code = code;
        result->reason = EXITED;
    } else if (ready == WAIT_FAILED)
        diagnose("waiting for command");
    else {
        if (limit && ready == WAIT_TIMEOUT) {
            if (!process_cpu_time(process, &result->cpu))
                return;
            if (result->cpu >= limit) {
                result->reason = CPU_LIMIT;
                return;
            }
        }
        *done = 0;
    }
}

void runner_stop(void)
{
    stopped = true;
    if (!TerminateJobObject(job, ERROR_REQUEST_ABORTED)) {
        diagnose("terminating command job");
        /* Trigger KILL_ON_JOB_CLOSE before waiting for the process. */
        CloseHandle(job);
        job = NULL;
    }
}

void runner_reap(answer *result)
{
    if (job) {
        JOBOBJECT_BASIC_ACCOUNTING_INFORMATION accounting;
        for (;;) {
            if (!QueryInformationJobObject(job, JobObjectBasicAccountingInformation,
                                           &accounting, sizeof(accounting), NULL)) {
                diagnose("checking command job cleanup");
                *result = (answer){ ERROR_RUNNER, 0, 0 };
                break;
            }
            if (!accounting.ActiveProcesses)
                break;
            Sleep(1);
        }
        CloseHandle(job);
    }
    if (WaitForSingleObject(process, INFINITE) != WAIT_OBJECT_0) {
        diagnose("waiting for command cleanup");
        *result = (answer){ ERROR_RUNNER, 0, 0 };
    } else if (!process_cpu_time(process, &result->cpu)) {
        *result = (answer){ ERROR_RUNNER, 0, 0 };
    } else if (result->reason == EXITED && limit && result->cpu >= limit &&
               (result->code == ERROR_NOT_ENOUGH_QUOTA ||
                result->code == (DWORD)STATUS_QUOTA_EXCEEDED)) {
        /* A command can also return these codes voluntarily. Only call
           it a quota termination when the CPU measurement agrees. */
        result->reason = CPU_LIMIT;
    }
    CloseHandle(process);
    process = NULL;
    stopped = false;
}

/* Observations for assertion-enabled builds. */
enum pool_state runner_permit(void)
{
    return permit == INVALID_HANDLE_VALUE ? CLOSED : locked ? LOCKED : SEARCHING;
}

enum process_state runner_life(void)
{
    return !process ? IDLE : stopped ? STOP_REQUESTED : ACTIVE;
}
#endif
