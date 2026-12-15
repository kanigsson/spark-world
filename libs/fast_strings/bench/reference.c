#include <string.h>

/* The benchmark uses one-based strings bounded by INT_MAX. */
int c_find(const unsigned char *s, int n, unsigned char item) {
    const unsigned char *p = memchr(s, item, n);
    return p ? (int)(p - s) + 1 : 0;
}

int c_count(const unsigned char *s, int n, unsigned char item) {
    int total = 0;
    for (int i = 0; i < n; ++i)
        total += s[i] == item;
    return total;
}

void c_replace(unsigned char *s, int n, unsigned char from, unsigned char to) {
    for (int i = 0; i < n; ++i)
        s[i] = s[i] == from ? to : s[i];
}
