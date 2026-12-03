#include "zmij-to-chars.h"
#include "../tests/oracle.hpp"
#include <bit>
#include <cstdint>
#include <cstdlib>

template <class T>
static size_t render(T x, unsigned mode, char *out) {
    if (mode == 2) return zmij::detail::write_constexpr(out, 64, x);
    if (mode == 0) return zmij::write(out, 64, x) - out;
    auto r = zmij::to_chars(out, out + 64, x, zmij::chars_format::scientific);
    if (r.ec != std::errc()) std::abort();
    return r.ptr - out;
}

extern "C" size_t zmij_format(unsigned single, uint64_t raw, unsigned mode, char *out) {
    return single ? render(std::bit_cast<float>(uint32_t(raw)), mode, out)
                  : render(std::bit_cast<double>(raw), mode, out);
}

extern "C" size_t oracle32(uint32_t raw, char* out) {
    return shortest_image<float>(raw, out);
}
