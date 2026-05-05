# mysa

Self-contained SAURIA 8x16 FP16/FP32 systolic-array smoke test using cocotb,
Verilator, and PULP/CVFPU `fpnew_fma`.

This directory does not depend on the original `sauria` checkout at build time.
You can copy the whole `mysa` directory to another Linux machine and run it there,
as long as the external tools below are installed.

## Directory

If your shell prompt is already inside `mysa`, run plain `make`.

```bash
cd path/to/mysa
make
```

If your shell prompt is one level above it, run `make -C mysa`.

```bash
cd path/to
make -C mysa
```

Do not run `make -C mysa` while already inside the `mysa` directory. That makes
`make` look for a nested `mysa/mysa` directory, which does not exist.

## What Is Included

All RTL needed by the test is inside this directory:

- `rtl/`: SAURIA systolic-array RTL and a small top-level wrapper.
- `third_party/cvfpu/`: minimal PULP/CVFPU `fpnew` files needed for FP16/FP32 FMA.
- `third_party/common_cells/`: minimal `common_cells` files needed by `fpnew`.
- `tests/`: cocotb testbench.
- `Makefile`: Verilator/cocotb build and simulation recipe.

No SAURIA submodule initialization is needed for `mysa`.

## External Tools

You still need these tools on the Linux machine:

- `make`
- `g++`
- `python3`
- `verilator`
- Python package `cocotb`

Ubuntu/Debian example:

```bash
sudo apt-get update
sudo apt-get install -y make g++ python3 python3-pip verilator
python3 -m pip install --user cocotb
```

Fedora example:

```bash
sudo dnf install -y make gcc-c++ python3 python3-pip verilator
python3 -m pip install --user cocotb
```

Check the tools:

```bash
verilator --version
cocotb-config --version
```

## Build And Simulate

The default `make` target does both steps:

1. Compiles the SystemVerilog design with Verilator.
2. Runs the cocotb FP32 8x16 matrix-multiply test by default.

By default the Makefile uses the fast Verilator build mode:

- `FAST_SIM=1`
- Verilator `-O3`
- generated C++ `-O3 -march=native`
- parallel C++ build using `JOBS=$(nproc)`

Run from inside `mysa`:

```bash
make
```

Run from the parent directory:

```bash
make -C mysa
```

Expected passing result:

```text
test_mysa_fp32_8x16.fp32_8x16_matmul passed
TESTS=1 PASS=1 FAIL=0
```

To run the original FP16 test instead, use:

```bash
make FP_WIDTH=16
```

To disable the fast simulation flags, run:

```bash
make FAST_SIM=0
```

To choose the number of C++ build jobs manually, run:

```bash
make JOBS=8
```

To force a clean rebuild:

```bash
make clean
make
```

or from the parent directory:

```bash
make -C mysa clean
make -C mysa
```

## What Is Tested

The default test drives an 8xK by Kx16 FP32 matrix multiply directly into the array with
systolic skewing and checks all 128 PE accumulators.

Main files:

- `rtl/mysa_fp16_8x16.sv`: cocotb-facing top module.
- `rtl/mysa_fp32_8x16.sv`: FP32 cocotb-facing top module.
- `rtl/fma_wrapper.sv`: adapter to PULP/CVFPU `fpnew_fma`.
- `tests/test_mysa_fp16_8x16.py`: cocotb test.
- `tests/test_mysa_fp32_8x16.py`: FP32 cocotb test.
- `Makefile`: local build and simulation recipe.

## Current Hardware Pipeline

The current verified FP configuration keeps the PE feedback path correctness
simple:

- `STAGES_MUL=0`
- `INTERMEDIATE_PIPELINE_STAGE=1`
- one local accumulator register per PE
- new A/B data can still enter the array every cycle when `en=1`

This is not the same thing as the fast Verilator build mode above. Increasing
PULP/CVFPU `fpnew_fma.NumPipeRegs` blindly would make the FMA result arrive
later, while this PE still feeds back a single `mac_q` accumulator every cycle.
That changes the accumulation dependency and is not a safe "make it faster"
switch for the current GEMM schedule.

To build a higher-frequency RTL version later, the PE schedule needs to change
with the FMA latency, for example by adding interleaved accumulator contexts or
by stalling/spacing dependent accumulations. Until that redesign is done, the
default RTL stays in the correctness-verified mode and the Makefile only turns
on maximum practical Verilator simulation speed.

## Third-Party Source Notes

The included third-party files are a minimal subset:

- CVFPU / fpnew: commit `8dc44406b1ccbc4487121710c1883e805f893965`
- common_cells: commit `ad22699793d98ef714f120c6268fe92d096a61e1`

Their license files are kept under `third_party/cvfpu/LICENSE` and
`third_party/common_cells/LICENSE`.
