#include "zmij-to-chars.h"
#include <bit>
#include <cstdint>
#include <cstdlib>

template <class T>
static size_t render(T x, bool scientific, char *out) {
    if (!scientific) return zmij::write(out, 64, x) - out;
    auto r = zmij::to_chars(out, out + 64, x, zmij::chars_format::scientific);
    if (r.ec != std::errc()) std::abort();
    return r.ptr - out;
}

extern "C" size_t zmij_format(unsigned single, uint64_t raw, unsigned scientific, char *out) {
    return single ? render(std::bit_cast<float>(uint32_t(raw)), scientific, out)
                  : render(std::bit_cast<double>(raw), scientific, out);
}
