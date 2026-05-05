module mysa_fp32_8x16 #(
    parameter int X = 16,
    parameter int Y = 8,
    parameter int FP_W = 32
)(
    input  logic                   clk,
    input  logic                   rst_n,
    input  logic                   clear,
    input  logic                   en,
    input  logic [Y*FP_W-1:0]      a_bus,
    input  logic [X*FP_W-1:0]      b_bus,
    output logic [Y*X*FP_W-1:0]    acc_bus
);

    localparam int IA_W = FP_W;
    localparam int IB_W = FP_W;
    localparam int OC_W = FP_W;
    localparam int TH_W = 2;

    logic [0:Y-1][IA_W-1:0] a_arr;
    logic [0:X-1][IB_W-1:0] b_arr;
    logic [0:Y-1][OC_W-1:0] c_arr;
    logic [0:Y-1][OC_W-1:0] c_scan_unused;
    logic [0:Y-1][0:X-1][OC_W-1:0] acc_arr;

    assign c_arr = '0;

    for (genvar y = 0; y < Y; y = y + 1) begin : gen_a_unpack
        assign a_arr[y] = a_bus[y*IA_W +: IA_W];
    end

    for (genvar x = 0; x < X; x = x + 1) begin : gen_b_unpack
        assign b_arr[x] = b_bus[x*IB_W +: IB_W];
    end

    for (genvar yy = 0; yy < Y; yy = yy + 1) begin : gen_acc_pack_y
        for (genvar xx = 0; xx < X; xx = xx + 1) begin : gen_acc_pack_x
            assign acc_bus[(yy*X + xx)*OC_W +: OC_W] = acc_arr[yy][xx];
        end
    end

    sa_array #(
        .ARITHMETIC(1),
        .MUL_TYPE(0),
        .M_APPROX(0),
        .MM_APPROX(0),
        .ADD_TYPE(0),
        .A_APPROX(0),
        .AA_APPROX(0),
        .X(X),
        .Y(Y),
        .IA_W(IA_W),
        .IB_W(IB_W),
        .OC_W(OC_W),
        .TH_W(TH_W),
        .STAGES_MUL(0),
        .INTERMEDIATE_PIPELINE_STAGE(1),
        .ZERO_GATING_MULT(0),
        .ZERO_GATING_ADD(0),
        .ZD_LOOKAHEAD(1),
        .EXTRA_CSREG(0)
    ) u_array (
        .i_clk(clk),
        .i_rstn(rst_n),
        .i_a_arr(a_arr),
        .i_b_arr(b_arr),
        .i_c_arr(c_arr),
        .i_reg_clear(clear),
        .i_pipeline_en(en),
        .i_cswitch_arr('0),
        .i_cscan_en(1'b0),
        .i_thres('0),
        .o_c_arr(c_scan_unused),
        .o_acc_arr(acc_arr)
    );

endmodule
