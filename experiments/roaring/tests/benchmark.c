#define _POSIX_C_SOURCE 200809L
#include <roaring/roaring.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <string.h>

static double now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec * 1e-9;
}

static void memory(const char *field) {
    FILE *f = fopen("/proc/self/status", "r");
    char line[256];
    if (!f) exit(1);
    while (fgets(line, sizeof line, f)) {
        if (strncmp(line, field, strlen(field)) == 0) {
            fputs(line, stdout);
            break;
        }
    }
    fclose(f);
}

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    uint32_t count = strtoul(argv[1], NULL, 10);
    uint32_t step = strtoul(argv[2], NULL, 10);
    double start = now();
    roaring_bitmap_t *b = roaring_bitmap_create();
    for (uint32_t i = 0; i < count; ++i) roaring_bitmap_add(b, i * step);
    double constructed = now();
    memory("VmRSS:");
    double encoding = now();
    size_t size = roaring_bitmap_portable_size_in_bytes(b);
    char *data = malloc(size);
    if (!data || roaring_bitmap_portable_serialize(b, data) != size) return 1;
    double encoded = now();
    roaring_bitmap_t *copy = roaring_bitmap_portable_deserialize_safe(data, size);
    double decoded = now();
    if (!copy || roaring_bitmap_get_cardinality(copy) != count) return 1;
    printf("construct: %.6f ms\nencode: %.6f ms\ndecode: %.6f ms\nbytes %zu\n",
           (constructed-start)*1000, (encoded-encoding)*1000,
           (decoded-encoded)*1000, size);
    memory("VmHWM:");
    roaring_bitmap_free(copy);
    roaring_bitmap_free(b);
    free(data);
}
