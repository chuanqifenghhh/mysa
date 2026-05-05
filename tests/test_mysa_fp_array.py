import os
import struct

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge


def env_int(name, default):
    return int(os.environ.get(name, default))


X = env_int("ARRAY_X", 16)
Y = env_int("ARRAY_Y", 8)
MAX_DIM = env_int("ARRAY_MAX_DIM", 32)
K = env_int("TEST_K", 6)
FP_WIDTH = env_int("FP_WIDTH", 32)
ELEM_W = FP_WIDTH
ELEM_MASK = (1 << ELEM_W) - 1
TEST_CASES = [case.strip() for case in os.environ.get(
    "TEST_CASES", "basic,zeros,signed,fractional"
).split(",") if case.strip()]

assert 1 <= MAX_DIM <= 32, f"ARRAY_MAX_DIM must be in [1,32], got {MAX_DIM}"
assert 1 <= X <= MAX_DIM, f"ARRAY_X must be in [1,{MAX_DIM}], got {X}"
assert 1 <= Y <= MAX_DIM, f"ARRAY_Y must be in [1,{MAX_DIM}], got {Y}"
assert K >= 1, f"TEST_K must be >= 1, got {K}"


def fp_bits(value):
    if FP_WIDTH == 16:
        return struct.unpack("<H", struct.pack("<e", float(value)))[0]
    if FP_WIDTH == 32:
        return struct.unpack("<I", struct.pack("<f", float(value)))[0]
    raise ValueError(f"unsupported FP_WIDTH={FP_WIDTH}")


def fp_value(bits):
    if FP_WIDTH == 16:
        return struct.unpack("<e", struct.pack("<H", bits & ELEM_MASK))[0]
    if FP_WIDTH == 32:
        return struct.unpack("<f", struct.pack("<I", bits & ELEM_MASK))[0]
    raise ValueError(f"unsupported FP_WIDTH={FP_WIDTH}")


def round_fp(value):
    return fp_value(fp_bits(value))


def pack_words(words):
    packed = 0
    for idx, word in enumerate(words):
        packed |= int(word & ELEM_MASK) << (idx * ELEM_W)
    return packed


def expected_matmul(a_mat, b_mat):
    acc = [[round_fp(0.0) for _ in range(X)] for _ in range(Y)]
    for k in range(K):
        for y in range(Y):
            for x in range(X):
                a = round_fp(a_mat[y][k])
                b = round_fp(b_mat[k][x])
                acc[y][x] = round_fp((a * b) + acc[y][x])
    return acc


def make_case(name):
    if name == "basic":
        a_mat = [[((y + 2 * k) % 5) - 2 for k in range(K)] for y in range(Y)]
        b_mat = [[((3 * k + x) % 7) - 3 for x in range(X)] for k in range(K)]
    elif name == "zeros":
        a_mat = [[0 if (y + k) % 3 == 0 else ((y - k) % 5) - 2 for k in range(K)] for y in range(Y)]
        b_mat = [[0 if (k + 2 * x) % 4 == 0 else ((2 * k + x) % 5) - 2 for x in range(X)] for k in range(K)]
    elif name == "signed":
        a_mat = [[-1 if (y + k) % 2 else 1 for k in range(K)] for y in range(Y)]
        b_mat = [[((x - k) % 3) - 1 for x in range(X)] for k in range(K)]
    elif name == "fractional":
        a_mat = [[0.5 * (((y + k) % 5) - 2) for k in range(K)] for y in range(Y)]
        b_mat = [[0.25 * (((2 * k + x) % 7) - 3) for x in range(X)] for k in range(K)]
    else:
        raise ValueError(f"unknown TEST_CASES entry: {name}")
    return a_mat, b_mat


async def reset_dut(dut):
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


async def clear_array(dut):
    dut.clear.value = 1
    dut.en.value = 0
    dut.a_bus.value = 0
    dut.b_bus.value = 0
    for _ in range(2):
        await RisingEdge(dut.clk)

    dut.clear.value = 0
    dut.en.value = 1


async def run_case(dut, name):
    await clear_array(dut)

    a_mat, b_mat = make_case(name)
    exp = expected_matmul(a_mat, b_mat)

    for cycle in range(K + Y + X + 4):
        a_vec = []
        b_vec = []

        for y in range(Y):
            k = cycle - y
            a_vec.append(fp_bits(a_mat[y][k]) if 0 <= k < K else 0)

        for x in range(X):
            k = cycle - x
            b_vec.append(fp_bits(b_mat[k][x]) if 0 <= k < K else 0)

        dut.a_bus.value = pack_words(a_vec)
        dut.b_bus.value = pack_words(b_vec)
        await RisingEdge(dut.clk)

    dut.a_bus.value = 0
    dut.b_bus.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)

    acc_word = int(dut.acc_bus.value)
    mismatches = []
    for y in range(Y):
        for x in range(X):
            got = (acc_word >> ((y * X + x) * ELEM_W)) & ELEM_MASK
            want = fp_bits(exp[y][x])
            if got != want:
                mismatches.append(
                    f"{name}: C[{y},{x}] got=0x{got:0{ELEM_W // 4}x} "
                    f"want=0x{want:0{ELEM_W // 4}x} value={exp[y][x]}"
                )

    assert not mismatches, "FP array matmul mismatches:\n" + "\n".join(mismatches[:16])


@cocotb.test()
async def fp_array_matmul_cases(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    for case in TEST_CASES:
        await run_case(dut, case)
