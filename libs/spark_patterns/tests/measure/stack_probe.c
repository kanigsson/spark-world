#include <stddef.h>
#include <stdlib.h>
#include <string.h>

static _Alignas(16) unsigned char scratch[8 * 1024 * 1024];
static size_t heap_calls, heap_requested;
static size_t outstanding, peak;
struct block { void *ptr; size_t size; };
static struct block active[8192];
static size_t secondary_requested;
static _Thread_local int recording;

void run_on_stack(void (*callback)(void), void *stack_top);

size_t stack_probe(void (*callback)(void)) {
    memset(scratch, 0xa5, sizeof scratch);
    heap_calls = 0;
    outstanding = peak = 0;
    memset(active, 0, sizeof active);
    heap_requested = 0;
    secondary_requested = 0;
    recording = 1;
    run_on_stack(callback, scratch + sizeof scratch);
    recording = 0;
    for (size_t i = 0; i < sizeof scratch; ++i)
        if (scratch[i] != 0xa5)
            return sizeof scratch - i;
    return 0;
}

size_t probe_heap_calls(void) { return heap_calls; }
size_t probe_heap_requested(void) { return heap_requested; }

size_t probe_heap_peak(void) { return peak; }
size_t probe_heap_outstanding(void) { return outstanding; }

static void *track(void *ptr, size_t bytes) {
    if (recording && !ptr && bytes)
        abort();
    if (recording && ptr) {
        ++heap_calls;
        heap_requested += bytes;
        outstanding += bytes;
        if (peak < outstanding) peak = outstanding;
        for (size_t i = 0; i < sizeof active / sizeof active[0]; ++i) {
            if (!active[i].ptr) {
                active[i] = (struct block){ptr, bytes};
                return ptr;
            }
        }
        abort();
    }
    return ptr;
}

/* A secondary-stack block can outlive the callback, but is released
   at task teardown. Keep accounting for those frees up to the next probe. */
static void untrack(void *ptr) {
    if (ptr && outstanding) {
        for (size_t i = 0; i < sizeof active / sizeof active[0]; ++i) {
            if (active[i].ptr == ptr) {
                outstanding -= active[i].size;
                active[i].ptr = NULL;
                return;
            }
        }
    }
}

void *__real_malloc(size_t);
void *__real_calloc(size_t, size_t);
void *__real_realloc(void *, size_t);
void __real_free(void *);
void *__wrap_malloc(size_t size) {
    return track(__real_malloc(size), size);
}
void *__wrap_calloc(size_t count, size_t size) {
    return track(__real_calloc(count, size), count * size);
}
void *__wrap_realloc(void *ptr, size_t size) {
    untrack(ptr);
    return track(__real_realloc(ptr, size), size);
}
void __wrap_free(void *ptr) {
    untrack(ptr);
    __real_free(ptr);
}

size_t probe_secondary_requests(void) { return secondary_requested; }

void *__real_system__secondary_stack__ss_allocate(ptrdiff_t, ptrdiff_t);
void *__wrap_system__secondary_stack__ss_allocate(ptrdiff_t size, ptrdiff_t alignment) {
    if (recording) {
        secondary_requested += size;
    }
    return __real_system__secondary_stack__ss_allocate(size, alignment);
}
