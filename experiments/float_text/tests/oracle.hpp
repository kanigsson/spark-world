// Source-width libstdc++ shortest conversion, with Float_Text's exponent spelling.
#pragma once
#include <algorithm>
#include <bit>
#include <charconv>
#include <cstdlib>

template<class Float, class Word>
size_t shortest_image(Word raw, char* out) {
    auto result = std::to_chars(out, out + 32, std::bit_cast<Float>(raw),
                                std::chars_format::scientific);
    if (result.ec != std::errc{}) std::abort();
    char* exponent = std::find(out, result.ptr, 'e');
    if (exponent == result.ptr) std::abort();
    char* read = exponent + 1;
    bool negative = *read == '-';
    if (negative || *read == '+') ++read;
    while (read != result.ptr && *read == '0') ++read;
    if (read == result.ptr) return exponent - out;
    char* write = exponent + 1;
    if (negative) *write++ = '-';
    while (read != result.ptr) *write++ = *read++;
    return write - out;
}
