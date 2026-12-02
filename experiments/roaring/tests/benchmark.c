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
    uint32_t hits = 0;
    start = now();
    for (uint32_t i = 0; i < count; ++i) hits += roaring_bitmap_contains(b, i * step);
    printf("lookup: %.6f ms\n", (now()-start)*1000);
    if (hits != count) return 1;
    roaring_bitmap_t *other = roaring_bitmap_create();
    for (uint32_t i = count/2; i < count + count/2; ++i) roaring_bitmap_add(other, i * step);
    const char *names[] = {"union", "intersection", "difference", "symmetric_difference"};
    roaring_bitmap_t *(*ops[])(const roaring_bitmap_t *, const roaring_bitmap_t *) = {
        roaring_bitmap_or, roaring_bitmap_and, roaring_bitmap_andnot, roaring_bitmap_xor
    };
    uint32_t expected[] = {count + count/2, count-count/2, count/2, 2*(count/2)};
    for (int i = 0; i < 4; ++i) {
        start = now();
        roaring_bitmap_t *result = ops[i](b, other);
        printf("%s: %.6f ms\n", names[i], (now()-start)*1000);
        if (roaring_bitmap_get_cardinality(result) != expected[i]) return 1;
        roaring_bitmap_free(result);
    }
    roaring_bitmap_free(other);
    roaring_bitmap_free(b);
    free(data);
}
