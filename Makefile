SIM ?= verilator
TOPLEVEL_LANG = verilog
.DEFAULT_GOAL := sim
JOBS ?= $(shell nproc 2>/dev/null || echo 1)
FAST_SIM ?= 0
SIM_FAST_MODEL ?= $(if $(filter 32,$(FP_WIDTH)),1,0)
CXX_OPT ?= $(if $(filter 1,$(FAST_SIM)),3,0)
VERILATOR_SPLIT ?= 1
VERILATOR_OUTPUT_SPLIT ?= 20000
VERILATOR_OUTPUT_SPLIT_CFUNCS ?= 10000
VERILATOR_VERILATE_JOBS ?= $(JOBS)
FP_WIDTH ?= 32
ARRAY_X ?= 16
ARRAY_Y ?= 8
ARRAY_MAX_DIM ?= 32
TEST_K ?= 6
TEST_CASES ?= basic,zeros,signed,fractional
FMA_PIPE_STAGES ?= 0
RTL_SMOKE_SEED ?= 1

define require_int_range
$(if $(shell expr "$(1)" : '^[0-9][0-9]*$$' >/dev/null && [ "$(1)" -ge "$(2)" ] && [ "$(1)" -le "$(3)" ] && echo ok),,$(error $(4) must be an integer in [$(2),$(3)]))
endef

PWD := $(shell pwd)
THIRD_PARTY_DIR := $(PWD)/third_party
CVFPU_DIR := $(THIRD_PARTY_DIR)/cvfpu
COMMON_CELLS_DIR := $(THIRD_PARTY_DIR)/common_cells

RTL_VERILOG_SOURCES = \
	$(PWD)/rtl/mysa_fp_array.sv \
	$(COMMON_CELLS_DIR)/src/cf_math_pkg.sv \
	$(CVFPU_DIR)/src/fpnew_pkg.sv \
	$(CVFPU_DIR)/src/fpnew_classifier.sv \
	$(COMMON_CELLS_DIR)/src/lzc.sv \
	$(CVFPU_DIR)/src/fpnew_rounding.sv \
	$(CVFPU_DIR)/src/fpnew_fma.sv \
	$(PWD)/rtl/fma_wrapper.sv \
	$(PWD)/rtl/zero_det_neg.sv \
	$(PWD)/rtl/sa_processing_element.sv \
	$(PWD)/rtl/sa_array.sv

VERILOG_SOURCES = \
	$(PWD)/rtl/mysa_fp_array.sv

ifeq ($(SIM_FAST_MODEL),1)
VERILOG_SOURCES += \
	$(PWD)/sim/fp32_fast_model.cpp
endif

ifeq ($(SIM_FAST_MODEL),0)
VERILOG_SOURCES = $(RTL_VERILOG_SOURCES)
endif

ifeq ($(filter $(FP_WIDTH),16 32),)
$(error FP_WIDTH must be 16 or 32)
endif

ifeq ($(filter $(FAST_SIM),0 1),)
$(error FAST_SIM must be 0 or 1)
endif

ifeq ($(filter $(SIM_FAST_MODEL),0 1),)
$(error SIM_FAST_MODEL must be 0 or 1)
endif

ifeq ($(filter $(VERILATOR_SPLIT),0 1),)
$(error VERILATOR_SPLIT must be 0 or 1)
endif

ifeq ($(SIM_FAST_MODEL),1)
ifneq ($(FP_WIDTH),32)
$(error SIM_FAST_MODEL=1 currently supports FP_WIDTH=32 only)
endif
endif

$(call require_int_range,$(ARRAY_MAX_DIM),1,32,ARRAY_MAX_DIM)
$(call require_int_range,$(ARRAY_X),1,$(ARRAY_MAX_DIM),ARRAY_X)
$(call require_int_range,$(ARRAY_Y),1,$(ARRAY_MAX_DIM),ARRAY_Y)
$(call require_int_range,$(TEST_K),1,1024,TEST_K)
$(call require_int_range,$(RTL_SMOKE_SEED),0,4294967295,RTL_SMOKE_SEED)

ifneq ($(FMA_PIPE_STAGES),0)
$(error FMA_PIPE_STAGES must remain 0 until the PE accumulator feedback path is redesigned)
endif

TOPLEVEL = mysa_fp_array
COCOTB_TEST_MODULES = test_mysa_fp_array
SIM_BUILD ?= sim_build/fp$(FP_WIDTH)_x$(ARRAY_X)_y$(ARRAY_Y)_max$(ARRAY_MAX_DIM)_fast$(SIM_FAST_MODEL)_fma$(FMA_PIPE_STAGES)_o$(CXX_OPT)

export FP_WIDTH ARRAY_X ARRAY_Y ARRAY_MAX_DIM TEST_K TEST_CASES
export PYTHONPATH := $(PWD)/tests:$(PYTHONPATH)

VERILOG_INCLUDE_DIRS += $(COMMON_CELLS_DIR)/include
COMPILE_ARGS += +define+COMMON_CELLS_ASSERTS_OFF
COMPILE_ARGS += -Wno-fatal -Wno-WIDTH -Wno-UNDRIVEN -Wno-UNUSEDSIGNAL
COMPILE_ARGS += -Wno-DECLFILENAME -Wno-PINCONNECTEMPTY -Wno-LITENDIAN
COMPILE_ARGS += -Wno-UNOPTFLAT
COMPILE_ARGS += -GX=$(ARRAY_X) -GY=$(ARRAY_Y) -GMAX_DIM=$(ARRAY_MAX_DIM)
COMPILE_ARGS += -GFP_W=$(FP_WIDTH) -GFMA_PIPE_STAGES=$(FMA_PIPE_STAGES)
COMPILE_ARGS += -GSIM_FAST_MODEL=$(SIM_FAST_MODEL)
COMPILE_ARGS += --verilate-jobs $(VERILATOR_VERILATE_JOBS)

ifeq ($(VERILATOR_SPLIT),1)
COMPILE_ARGS += --output-split $(VERILATOR_OUTPUT_SPLIT)
COMPILE_ARGS += --output-split-cfuncs $(VERILATOR_OUTPUT_SPLIT_CFUNCS)
endif

CXX_FLAGS := -O$(CXX_OPT)

ifeq ($(FAST_SIM),1)
CXX_FLAGS += -march=native
endif

COMPILE_ARGS += -CFLAGS "$(CXX_FLAGS)"
BUILD_ARGS += -j$(JOBS) OPT_FAST=-O$(CXX_OPT) OPT_SLOW=-O$(CXX_OPT) OPT_GLOBAL=-O$(CXX_OPT)

.PHONY: rtl-smoke
RTL_SMOKE_BUILD ?= sim_build/rtl_smoke_fp$(FP_WIDTH)_x$(ARRAY_X)_y$(ARRAY_Y)_k$(TEST_K)_seed$(RTL_SMOKE_SEED)_o$(CXX_OPT)
rtl-smoke:
	mkdir -p $(RTL_SMOKE_BUILD)
	verilator -cc --exe --build -j $(JOBS) -Mdir $(RTL_SMOKE_BUILD) \
		--top-module mysa_fp_array --prefix Vtop -o Vtop \
		+define+COMMON_CELLS_ASSERTS_OFF \
		-Wno-fatal -Wno-WIDTH -Wno-UNDRIVEN -Wno-UNUSEDSIGNAL \
		-Wno-DECLFILENAME -Wno-PINCONNECTEMPTY -Wno-LITENDIAN -Wno-UNOPTFLAT \
		-GX=$(ARRAY_X) -GY=$(ARRAY_Y) -GMAX_DIM=$(ARRAY_MAX_DIM) \
		-GFP_W=$(FP_WIDTH) -GFMA_PIPE_STAGES=0 -GSIM_FAST_MODEL=0 \
		--verilate-jobs $(VERILATOR_VERILATE_JOBS) \
		$(if $(filter 1,$(VERILATOR_SPLIT)),--output-split $(VERILATOR_OUTPUT_SPLIT) --output-split-cfuncs $(VERILATOR_OUTPUT_SPLIT_CFUNCS),) \
		-CFLAGS "-O$(CXX_OPT) -DRTL_SMOKE_X=$(ARRAY_X) -DRTL_SMOKE_Y=$(ARRAY_Y) -DRTL_SMOKE_K=$(TEST_K) -DRTL_SMOKE_FP_WIDTH=$(FP_WIDTH) -DRTL_SMOKE_SEED=$(RTL_SMOKE_SEED)" \
		+incdir+$(COMMON_CELLS_DIR)/include \
		$(RTL_VERILOG_SOURCES) $(PWD)/sim/rtl_smoke.cpp
	$(RTL_SMOKE_BUILD)/Vtop

include $(shell cocotb-config --makefiles)/Makefile.sim
