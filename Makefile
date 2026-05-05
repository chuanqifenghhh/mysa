SIM ?= verilator
TOPLEVEL_LANG = verilog
JOBS ?= $(shell nproc 2>/dev/null || echo 1)
FAST_SIM ?= 1
FP_WIDTH ?= 32

PWD := $(shell pwd)
THIRD_PARTY_DIR := $(PWD)/third_party
CVFPU_DIR := $(THIRD_PARTY_DIR)/cvfpu
COMMON_CELLS_DIR := $(THIRD_PARTY_DIR)/common_cells

VERILOG_SOURCES = \
	$(COMMON_CELLS_DIR)/src/cf_math_pkg.sv \
	$(CVFPU_DIR)/src/fpnew_pkg.sv \
	$(CVFPU_DIR)/src/fpnew_classifier.sv \
	$(COMMON_CELLS_DIR)/src/lzc.sv \
	$(CVFPU_DIR)/src/fpnew_rounding.sv \
	$(CVFPU_DIR)/src/fpnew_fma.sv \
	$(PWD)/rtl/fma_wrapper.sv \
	$(PWD)/rtl/zero_det_neg.sv \
	$(PWD)/rtl/sa_processing_element.sv \
	$(PWD)/rtl/sa_array.sv \
	$(PWD)/rtl/mysa_fp16_8x16.sv \
	$(PWD)/rtl/mysa_fp32_8x16.sv

ifeq ($(FP_WIDTH),16)
TOPLEVEL = mysa_fp16_8x16
COCOTB_TEST_MODULES = test_mysa_fp16_8x16
else ifeq ($(FP_WIDTH),32)
TOPLEVEL = mysa_fp32_8x16
COCOTB_TEST_MODULES = test_mysa_fp32_8x16
else
$(error FP_WIDTH must be 16 or 32)
endif

export PYTHONPATH := $(PWD)/tests:$(PYTHONPATH)

VERILOG_INCLUDE_DIRS += $(COMMON_CELLS_DIR)/include
COMPILE_ARGS += +define+COMMON_CELLS_ASSERTS_OFF
COMPILE_ARGS += -Wno-fatal -Wno-WIDTH -Wno-UNDRIVEN -Wno-UNUSEDSIGNAL
COMPILE_ARGS += -Wno-DECLFILENAME -Wno-PINCONNECTEMPTY -Wno-LITENDIAN
COMPILE_ARGS += -Wno-UNOPTFLAT

ifeq ($(FAST_SIM),1)
COMPILE_ARGS += -O3 -CFLAGS "-O3 -march=native"
BUILD_ARGS += -j$(JOBS) OPT_FAST=-O3 OPT_SLOW=-O3 OPT_GLOBAL=-O3
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
