#include <cmath>
#include <cstdint>
#include <cstring>
#include <iomanip>
#include <iostream>
#include <random>
#include <sstream>
#include <vector>

#include "Vtop.h"
#include "verilated.h"

#ifndef RTL_SMOKE_X
#define RTL_SMOKE_X 4
#endif

#ifndef RTL_SMOKE_Y
#define RTL_SMOKE_Y 4
#endif

#ifndef RTL_SMOKE_K
#define RTL_SMOKE_K 4
#endif

#ifndef RTL_SMOKE_FP_WIDTH
#define RTL_SMOKE_FP_WIDTH 32
#endif

#ifndef RTL_SMOKE_SEED
#define RTL_SMOKE_SEED 1
#endif

namespace {

constexpr int X = RTL_SMOKE_X;
constexpr int Y = RTL_SMOKE_Y;
constexpr int K = RTL_SMOKE_K;
constexpr int FP_WIDTH = RTL_SMOKE_FP_WIDTH;
constexpr std::uint32_t SEED = RTL_SMOKE_SEED;

static_assert(FP_WIDTH == 32, "rtl-smoke currently supports FP_WIDTH=32 only");

struct Inputs {
    std::vector<float> a;
    std::vector<float> b;
};

std::uint32_t fp32_bits(float value) {
    std::uint32_t bits;
    std::memcpy(&bits, &value, sizeof(bits));
    return bits;
}

float fp32_from_bits(std::uint32_t bits) {
    float value;
    std::memcpy(&value, &bits, sizeof(value));
    return value;
}

void clear_wide(WData* words, int count) {
    for (int idx = 0; idx < count; ++idx) {
        words[idx] = 0;
    }
}

void set_lane(WData* words, int lane, std::uint32_t bits) {
    words[lane] = bits;
}

void tick(Vtop& top, VerilatedContext& context) {
    top.clk = 0;
    top.eval();
    context.timeInc(5);

    top.clk = 1;
    top.eval();
    context.timeInc(5);
}

Inputs make_random_inputs() {
    std::mt19937 rng(SEED);
    std::uniform_int_distribution<int> dist(-8, 8);
    Inputs inputs{std::vector<float>(Y * K), std::vector<float>(K * X)};

    for (float& value : inputs.a) {
        value = static_cast<float>(dist(rng)) * 0.25f;
    }

    for (float& value : inputs.b) {
        value = static_cast<float>(dist(rng)) * 0.25f;
    }

    return inputs;
}

std::vector<std::uint32_t> expected_bits(const Inputs& inputs) {
    std::vector<float> acc(Y * X, 0.0f);

    for (int k = 0; k < K; ++k) {
        for (int y = 0; y < Y; ++y) {
            for (int x = 0; x < X; ++x) {
                float a = inputs.a[y * K + k];
                float b = inputs.b[k * X + x];
                acc[y * X + x] = std::fma(a, b, acc[y * X + x]);
            }
        }
    }

    std::vector<std::uint32_t> bits(Y * X);
    for (int idx = 0; idx < Y * X; ++idx) {
        bits[idx] = fp32_bits(acc[idx]);
    }
    return bits;
}

}  // namespace

int main(int argc, char** argv) {
    VerilatedContext context;
    context.commandArgs(argc, argv);

    Vtop top{&context};
    Inputs inputs = make_random_inputs();
    clear_wide(top.a_bus, Y);
    clear_wide(top.b_bus, X);

    top.clk = 0;
    top.rst_n = 0;
    top.clear = 1;
    top.en = 0;

    for (int cycle = 0; cycle < 4; ++cycle) {
        tick(top, context);
    }

    top.rst_n = 1;
    for (int cycle = 0; cycle < 2; ++cycle) {
        tick(top, context);
    }

    top.clear = 1;
    top.en = 0;
    clear_wide(top.a_bus, Y);
    clear_wide(top.b_bus, X);
    for (int cycle = 0; cycle < 2; ++cycle) {
        tick(top, context);
    }

    top.clear = 0;
    top.en = 1;

    for (int cycle = 0; cycle < K + Y + X + 4; ++cycle) {
        clear_wide(top.a_bus, Y);
        clear_wide(top.b_bus, X);

        for (int y = 0; y < Y; ++y) {
            int k = cycle - y;
            if (0 <= k && k < K) {
                set_lane(top.a_bus, y, fp32_bits(inputs.a[y * K + k]));
            }
        }

        for (int x = 0; x < X; ++x) {
            int k = cycle - x;
            if (0 <= k && k < K) {
                set_lane(top.b_bus, x, fp32_bits(inputs.b[k * X + x]));
            }
        }

        tick(top, context);
    }

    clear_wide(top.a_bus, Y);
    clear_wide(top.b_bus, X);
    for (int cycle = 0; cycle < 3; ++cycle) {
        tick(top, context);
    }

    auto expected = expected_bits(inputs);
    int mismatches = 0;

    for (int y = 0; y < Y; ++y) {
        for (int x = 0; x < X; ++x) {
            int idx = y * X + x;
            std::uint32_t got = top.acc_bus[idx];
            std::uint32_t want = expected[idx];

            if (got != want) {
                ++mismatches;
                if (mismatches <= 16) {
                    std::cerr << "Mismatch C[" << y << "][" << x << "] got=0x"
                              << std::hex << std::setw(8) << std::setfill('0') << got
                              << " want=0x" << std::setw(8) << want << std::dec
                              << " want_value=" << fp32_from_bits(want) << "\n";
                }
            }
        }
    }

    top.final();

    if (mismatches != 0) {
        std::cerr << "RTL smoke failed with " << mismatches << " mismatches\n";
        return 1;
    }

    std::cout << "RTL smoke passed: FP32 " << Y << "x" << X
              << ", K=" << K << ", random seed=" << SEED << "\n";
    return 0;
}
