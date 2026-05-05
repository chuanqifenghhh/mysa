// Adapter from SAURIA's PE FMA interface to the original PULP/CVFPU fpnew_fma.

module fma_wrapper #(
    parameter MUL_TYPE = 0,
    parameter M_APPROX = 0,
    parameter MM_APPROX = 0,
    parameter ADD_TYPE = 0,
    parameter A_APPROX = 0,
    parameter AA_APPROX = 0,
    parameter STAGES = 0,
    parameter INTERMEDIATE_PIPELINE_STAGE = 1,
    parameter ZERO_GATING_MULT = 1,
    parameter FP_W = 16
)(
    input  logic            i_clk,
    input  logic            i_rstn,
    input  logic [FP_W-1:0] i_a,
    input  logic [FP_W-1:0] i_b,
    input  logic [FP_W-1:0] i_c,
    input  logic            i_msel,
    input  logic            i_pipeline_en,
    output logic [FP_W-1:0] o_c
);

    localparam fpnew_pkg::fp_format_e FpFormat = (FP_W == 32) ? fpnew_pkg::FP32 : fpnew_pkg::FP16;
    localparam int unsigned WIDTH = fpnew_pkg::fp_width(FpFormat);

    logic [2:0][WIDTH-1:0] operands;
    fpnew_pkg::status_t status_unused;

    initial begin
        assert ((FP_W == 16) || (FP_W == 32))
            else $fatal(1, "fma_wrapper only supports FP_W=16 or FP_W=32");
    end

    assign operands[0] = i_a;
    assign operands[1] = i_b;
    assign operands[2] = i_msel ? '0 : i_c;

    fpnew_fma #(
        .FpFormat(FpFormat),
        .NumPipeRegs(STAGES),
        .PipeConfig(fpnew_pkg::BEFORE),
        .TagType(logic),
        .AuxType(logic)
    ) u_fpnew_fma (
        .clk_i(i_clk),
        .rst_ni(i_rstn),
        .operands_i(operands),
        .is_boxed_i(3'b111),
        .rnd_mode_i(fpnew_pkg::RNE),
        .op_i(fpnew_pkg::FMADD),
        .op_mod_i(1'b0),
        .tag_i(1'b0),
        .aux_i(1'b0),
        .in_valid_i(i_pipeline_en),
        .in_ready_o(),
        .flush_i(1'b0),
        .result_o(o_c),
        .status_o(status_unused),
        .extension_bit_o(),
        .tag_o(),
        .aux_o(),
        .out_valid_o(),
        .out_ready_i(1'b1),
        .busy_o()
    );

endmodule
