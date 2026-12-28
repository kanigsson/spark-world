#ifdef _WIN32
#include <windows.h>
#include <shellapi.h>
#include <io.h>
#include <fcntl.h>
#else
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
/* The original argv saved by the GNAT binder. */
extern int gnat_argc;
extern char **gnat_argv;
#endif
#include "run.h"

path_char **args;
FILE *status;
static int argc;
paths files;
static bool reporting;

void runner_init(int *count, enum platform *host)
{
    files = (paths){0};
#ifdef _WIN32
    /* Do not round-trip paths through the active ANSI code page. */
    args = CommandLineToArgvW(GetCommandLineW(), &argc);
    *host = WINDOWS_HOST;
#else
    *host = UNIX_HOST;
    /* Reserve the standard descriptors before opening a status file,
       pool or pipe. Never give a child a control descriptor as stdio. */
    for (int fd = 0; fd <= STDERR_FILENO; ++fd) {
        if (fcntl(fd, F_GETFD) < 0 && open("/dev/null", O_RDWR) != fd) {
            *count = -1;
            return;
        }
    }
    args = gnat_argv;
    argc = gnat_argc;
#endif
    *count = args ? argc - 1 : -1;
}

int runner_arg_count(void)
{
    return args ? argc - 1 : -1;
}

int runner_length(int arg)
{
    /* Element's checked precondition asks for the length at every
       position. argv is immutable and only the main thread reads it. */
    static int previous, length;
    if (arg != previous) {
#ifdef _WIN32
        length = (int)wcslen(args[arg]);
#else
        length = (int)strlen(args[arg]);
#endif
        previous = arg;
    }
    return length;
}

uint16_t runner_element(int arg, int pos)
{
    return args[arg][pos - 1];
}

void runner_configure(const paths *options)
{
    files = *options;
}

int runner_has_pool(void)
{
    return files.pool != 0;
}

void runner_help(int error)
{
    fputs("Usage: slotrun [OPTIONS] -- COMMAND [ARG ...]\n"
          "  --pool FILE    Share one slot per byte in an existing file\n"
          "  --wall SEC     Wall time after admission\n"
          "  --cpu SEC      CPU time per process\n"
          "  --memory MIB   Memory per process\n"
          "  --parent PID   Cancel when the calling process exits\n"
          "  --cancel FILE  Cancel when this path exists\n"
          "  --input FILE   Read stdin from a file\n"
          "  --output FILE  Create combined stdout/stderr file\n"
          "  --status FILE  Create JSON Lines event log\n"
          "Limits are unsigned integers, zero means unlimited.\n",
          error ? stderr : stdout);
}

void runner_open_status(int *ok)
{
    if (files.report) {
#ifdef _WIN32
        HANDLE file = CreateFileW(args[files.report], GENERIC_WRITE,
                                  FILE_SHARE_READ, NULL, CREATE_NEW, 0, NULL);
        if (file == INVALID_HANDLE_VALUE) {
            fprintf(stderr, "creating status file: Windows error %lu\n", GetLastError());
            *ok = 0;
            return;
        }
        int fd = _open_osfhandle((intptr_t)file, _O_WRONLY | _O_BINARY);
        if (fd >= 0) {
            status = _fdopen(fd, "wb");
            if (!status)
                _close(fd);
        } else
            CloseHandle(file);
#else
        status = fopen(args[files.report], "wx");
#endif
        if (!status) {
            perror("creating status file");
            *ok = 0;
            return;
        }
    }
    reporting = true;
    *ok = 1;
}

int runner_writing(void)
{
    return reporting;
}

void runner_started(void)
{
    if (status) {
        fputs("{\"event\":\"started\"}\n", status);
        fflush(status);
    }
}

void runner_finish(const answer *result, int *ok)
{
    static const char *const names[] = {
        "error", "exit", "signal", "cpu", "wall", "cancelled", "parent-lost"
    };
    *ok = 1;
    if (status) {
        fprintf(status, "{\"event\":\"finished\",\"reason\":\"%s\","
                "\"code\":%lu,\"cpu_seconds\":%.6f}\n",
                names[result->reason], (unsigned long)result->code, result->cpu);
        int failed = ferror(status);
        if (fclose(status) || failed) {
            fputs("cannot write status file\n", stderr);
            *ok = 0;
        }
        status = NULL;
    }
    reporting = false;
}
