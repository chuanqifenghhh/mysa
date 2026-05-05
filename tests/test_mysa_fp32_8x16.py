import struct

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge


X = 16
Y = 8
K = 6
ELEM_W = 32


def f32_bits(value):
    return struct.unpack("<I", struct.pack("<f", float(value)))[0]


def f32(value):
    return struct.unpack("<f", struct.pack("<f", float(value)))[0]


def pack_fp32(words):
    packed = 0
    for idx, word in enumerate(words):
        packed |= int(word & 0xFFFFFFFF) << (idx * ELEM_W)
    return packed


def expected_matmul(a_mat, b_mat):
    acc = [[0.0 for _ in range(X)] for _ in range(Y)]
    for k in range(K):
        for y in range(Y):
            for x in range(X):
                acc[y][x] = f32(acc[y][x] + a_mat[y][k] * b_mat[k][x])
    return acc


@cocotb.test()
async def fp32_8x16_matmul(dut):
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
            a_vec.append(f32_bits(a_mat[y][k]) if 0 <= k < K else 0)

        for x in range(X):
            k = cycle - x
            b_vec.append(f32_bits(b_mat[k][x]) if 0 <= k < K else 0)

        dut.a_bus.value = pack_fp32(a_vec)
        dut.b_bus.value = pack_fp32(b_vec)
        await RisingEdge(dut.clk)

    dut.a_bus.value = 0
    dut.b_bus.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)

    acc_word = int(dut.acc_bus.value)
    mismatches = []
    for y in range(Y):
        for x in range(X):
            got = (acc_word >> ((y * X + x) * ELEM_W)) & 0xFFFFFFFF
            want = f32_bits(exp[y][x])
            if got != want:
                mismatches.append(f"C[{y},{x}] got=0x{got:08x} want=0x{want:08x} value={exp[y][x]}")

    assert not mismatches, "FP32 8x16 matmul mismatches:\n" + "\n".join(mismatches[:16])
