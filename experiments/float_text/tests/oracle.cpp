// Exercise libstdc++'s source-width shortest scientific conversion.
#include <array>
#include <bit>
#include <charconv>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <string>
#include <string_view>

template<class Float, class Word>
void format(Word bits) {
    std::array<char, 32> buffer;
    auto result = std::to_chars(buffer.data(), buffer.data() + buffer.size(),
                                std::bit_cast<Float>(bits), std::chars_format::scientific);
    if (result.ec != std::errc{}) std::abort();
    std::string_view text(buffer.data(), result.ptr);
    auto pos = text.find('e');
    std::cout << text.substr(0, pos);
    int exp = std::stoi(std::string(text.substr(pos + 1)));
    if (exp) std::cout << 'e' << exp;
    std::cout << '\n';
}

int main() {
    char width;
    std::uint64_t bits;
    while (std::cin >> width >> bits) {
        if (width == 's') format<float>(static_cast<std::uint32_t>(bits));
        else format<double>(bits);
    }
}
