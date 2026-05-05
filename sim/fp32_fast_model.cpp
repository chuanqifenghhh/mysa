#include <cmath>
#include <cstdint>
#include <cstring>

extern "C" std::uint32_t mysa_fp32_fma_bits(
    std::uint32_t a_bits,
    std::uint32_t b_bits,
    std::uint32_t c_bits
) {
    float a;
    float b;
    float c;
    std::uint32_t result_bits;

    std::memcpy(&a, &a_bits, sizeof(a));
    std::memcpy(&b, &b_bits, sizeof(b));
    std::memcpy(&c, &c_bits, sizeof(c));

    float result = std::fma(a, b, c);
    std::memcpy(&result_bits, &result, sizeof(result_bits));
    return result_bits;
}
