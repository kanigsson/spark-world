#include "oracle.hpp"
#include <cstdint>
#include <iostream>

int main() {
    char width;
    std::uint64_t bits;
    char out[32];
    while (std::cin >> width >> bits) {
        auto length = width == 's'
            ? shortest_image<float>(static_cast<std::uint32_t>(bits), out)
            : shortest_image<double>(bits, out);
        std::cout.write(out, length) << '\n';
    }
}
