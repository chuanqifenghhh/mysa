# Third-Party Sources

This directory contains the minimal third-party SystemVerilog sources needed to
simulate `mysa` without depending on the original SAURIA checkout.

## CVFPU / fpnew

Source: `https://github.com/openhwgroup/cvfpu`

Copied files:

- `src/fpnew_pkg.sv`
- `src/fpnew_classifier.sv`
- `src/fpnew_rounding.sv`
- `src/fpnew_fma.sv`

Commit used: `8dc44406b1ccbc4487121710c1883e805f893965`

License: `cvfpu/LICENSE`

## common_cells

Source: `https://github.com/pulp-platform/common_cells`

Copied files:

- `src/cf_math_pkg.sv`
- `src/lzc.sv`
- `include/common_cells/registers.svh`

Commit used: `ad22699793d98ef714f120c6268fe92d096a61e1`

License: `common_cells/LICENSE`
