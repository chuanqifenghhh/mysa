import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge


X = 16
Y = 8
K = 6
ELEM_W = 16


def f16_bits(value):
    if value == 0:
        return 0

    sign = 1 if value < 0 else 0
    magnitude = abs(int(value))
    exponent = magnitude.bit_length() - 1
    exp_bits = exponent + 15

    if exponent <= 10:
        frac_bits = (magnitude - (1 << exponent)) << (10 - exponent)
    else:
        shifted = magnitude >> (exponent - 10)
        remainder = magnitude & ((1 << (exponent - 10)) - 1)
        halfway = 1 << (exponent - 11)
        round_up = remainder > halfway or (remainder == halfway and (shifted & 1))
        shifted += 1 if round_up else 0
        if shifted == 2048:
            shifted = 1024
            exp_bits += 1
        frac_bits = shifted & 0x3FF

    return (sign << 15) | (exp_bits << 10) | frac_bits


def pack_fp16(words):
    packed = 0
    for idx, word in enumerate(words):
        packed |= int(word & 0xFFFF) << (idx * ELEM_W)
    return packed


def expected_matmul(a_mat, b_mat):
    acc = [[0 for _ in range(X)] for _ in range(Y)]
    for k in range(K):
        for y in range(Y):
            for x in range(X):
                acc[y][x] += a_mat[y][k] * b_mat[k][x]
    return acc


@cocotb.test()
async def fp16_8x16_matmul(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    dut.rst_n.value = 0
    dut.clear.value = 1
    dut.en.value = 0
    dut.a_bus.value = 0
    dut.b_bus.value = 0

    for _ in range(4):
        await RisingEdge(dut.clk)

    dut.rst_n.value = 1
    for _ in range(2):
        await RisingEdge(dut.clk)

    dut.clear.value = 0
    dut.en.value = 1

    a_mat = [[((y + 2 * k) % 5) - 2 for k in range(K)] for y in range(Y)]
    b_mat = [[((3 * k + x) % 7) - 3 for x in range(X)] for k in range(K)]
    exp = expected_matmul(a_mat, b_mat)

    for cycle in range(K + Y + X + 4):
        a_vec = []
        b_vec = []

        for y in range(Y):
            k = cycle - y
            a_vec.append(f16_bits(a_mat[y][k]) if 0 <= k < K else 0)

        for x in range(X):
            k = cycle - x
            b_vec.append(f16_bits(b_mat[k][x]) if 0 <= k < K else 0)

        dut.a_bus.value = pack_fp16(a_vec)
        dut.b_bus.value = pack_fp16(b_vec)
        await RisingEdge(dut.clk)

    dut.a_bus.value = 0
    dut.b_bus.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)

    acc_word = int(dut.acc_bus.value)
    mismatches = []
    for y in range(Y):
        for x in range(X):
            got = (acc_word >> ((y * X + x) * ELEM_W)) & 0xFFFF
            want = f16_bits(exp[y][x])
            if got != want:
                mismatches.append(f"C[{y},{x}] got=0x{got:04x} want=0x{want:04x} value={exp[y][x]}")

    assert not mismatches, "FP16 8x16 matmul mismatches:\n" + "\n".join(mismatches[:16])
