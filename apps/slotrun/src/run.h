/* C side of native.ads. Each invocation owns one set of resources. */
#ifndef SLOTRUN_H
#define SLOTRUN_H

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#ifdef _WIN32
#include <wchar.h>
typedef wchar_t path_char;
#else
typedef char path_char;
#endif

enum wait_kind { PENDING, POLL_ERROR, EXIT_STATUS, QUOTA_STATUS, SIGNAL_STATUS, XCPU_STATUS };
typedef struct {
    enum wait_kind kind;
    uint32_t code;
    double sample;
} observation;

enum reap_state { COLLECTED, LAUNCH_FAILED, REAP_FAILED };
typedef struct {
    enum reap_state state;
    double cpu;
} cleanup;

enum reason { ERROR_RUNNER, EXITED, SIGNALED, CPU_LIMIT, WALL_LIMIT, CANCEL, PARENT_LOST };
typedef struct {
    enum reason reason;
    uint32_t code;
    double cpu;
} answer;

typedef struct {
    int pool, report, cancel, input, output, command;
} paths;

enum pool_state { CLOSED, SEARCHING, LOCKED };
enum process_state { IDLE, ACTIVE, STOP_REQUESTED };
enum pool_state runner_permit(void);
enum process_state runner_life(void);
int runner_writing(void);

enum attempt { BUSY, ACQUIRED, FAILED };
enum client_state { ALIVE, CANCELLED, LOST };

extern path_char **args;
extern paths files;
extern FILE *status;

void runner_init(int *count, int *wide);
int runner_arg_count(void);
int runner_length(int arg);
uint16_t runner_element(int arg, int pos);
int runner_has_pool(void);
void runner_configure(const paths *options);
void runner_help(int error);
void runner_watch(uint32_t pid, int *ok);
void runner_check(enum client_state *state);
void runner_open_pool(uint32_t *first, uint32_t *slots, int *ok);
void runner_try_lock(uint32_t slot, enum attempt *result);
void runner_pause(int ms);
void runner_release(void);
void runner_open_status(int *ok);
void runner_started(void);
void runner_launch(const uint16_t *command, uint32_t cpu, uint64_t bytes, int *ok);
uint64_t runner_elapsed(void);
void runner_poll(int ms, observation *seen);
void runner_stop(void);
void runner_reap(cleanup *final);
void runner_finish(const answer *result, int *ok);
#endif
