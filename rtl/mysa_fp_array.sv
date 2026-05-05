module mysa_fp_array #(
    parameter int X = 16,
    parameter int Y = 8,
    parameter int MAX_DIM = 32,
    parameter int FP_W = 32,
    parameter int FMA_PIPE_STAGES = 0,
    parameter int SIM_FAST_MODEL = 0,
    parameter int INTERMEDIATE_PIPELINE_STAGE = 1,
    parameter int ZERO_GATING_MULT = 0,
    parameter int ZERO_GATING_ADD = 0,
    parameter int ZD_LOOKAHEAD = 1,
    parameter int EXTRA_CSREG = 0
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

    initial begin
        assert ((X > 0) && (Y > 0))
            else $fatal(1, "mysa_fp_array requires X > 0 and Y > 0");
        assert ((MAX_DIM > 0) && (MAX_DIM <= 32))
            else $fatal(1, "mysa_fp_array requires MAX_DIM in [1,32]");
        assert ((X <= MAX_DIM) && (Y <= MAX_DIM))
            else $fatal(1, "mysa_fp_array requires X and Y <= MAX_DIM");
        assert ((FP_W == 16) || (FP_W == 32))
            else $fatal(1, "mysa_fp_array only supports FP_W=16 or FP_W=32");
        assert (FMA_PIPE_STAGES == 0)
            else $fatal(1, "current single-accumulator PE supports FMA_PIPE_STAGES=0 only");
        assert ((SIM_FAST_MODEL == 0) || (SIM_FAST_MODEL == 1))
            else $fatal(1, "mysa_fp_array requires SIM_FAST_MODEL=0 or 1");
        assert ((SIM_FAST_MODEL == 0) || (FP_W == 32))
            else $fatal(1, "SIM_FAST_MODEL=1 currently supports FP_W=32 only");
    end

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

    generate
        if (SIM_FAST_MODEL == 1) begin : gen_sim_fast_model
            import "DPI-C" function int unsigned mysa_fp32_fma_bits(
                input int unsigned a_bits,
                input int unsigned b_bits,
                input int unsigned c_bits
            );

            logic [0:Y-1][0:X-1][FP_W-1:0] sim_a_at;
            logic [0:Y-1][0:X-1][FP_W-1:0] sim_b_at;
            logic [0:Y-1][0:X-1][FP_W-1:0] sim_a_pipe;
            logic [0:Y-1][0:X-1][FP_W-1:0] sim_b_pipe;

            function automatic logic [FP_W-1:0] fp32_fast_fma_bits(
                input logic [FP_W-1:0] a_bits,
                input logic [FP_W-1:0] b_bits,
                input logic [FP_W-1:0] c_bits
            );
                begin
                    fp32_fast_fma_bits = mysa_fp32_fma_bits(
                        a_bits[31:0],
                        b_bits[31:0],
                        c_bits[31:0]
                    );
                end
            endfunction

            always_comb begin : sim_fast_inputs
                for (int yy = 0; yy < Y; yy = yy + 1) begin
                    for (int xx = 0; xx < X; xx = xx + 1) begin
                        if (xx == 0) begin
                            sim_a_at[yy][xx] = a_arr[yy];
                        end else begin
                            sim_a_at[yy][xx] = sim_a_pipe[yy][xx-1];
                        end

                        if (yy == 0) begin
                            sim_b_at[yy][xx] = b_arr[xx];
                        end else begin
                            sim_b_at[yy][xx] = sim_b_pipe[yy-1][xx];
                        end
                    end
                end
            end

            always_ff @(posedge clk or negedge rst_n) begin : sim_fast_step
                if (!rst_n) begin
                    for (int yy = 0; yy < Y; yy = yy + 1) begin
                        for (int xx = 0; xx < X; xx = xx + 1) begin
                            acc_arr[yy][xx] <= '0;
                        end
                    end

                    for (int yy = 0; yy < Y; yy = yy + 1) begin
                        for (int xx = 0; xx < X; xx = xx + 1) begin
                            sim_a_pipe[yy][xx] <= '0;
                        end
                    end

                    for (int yy = 0; yy < Y; yy = yy + 1) begin
                        for (int xx = 0; xx < X; xx = xx + 1) begin
                            sim_b_pipe[yy][xx] <= '0;
                        end
                    end
                end else begin
                    if (clear) begin
                        for (int yy = 0; yy < Y; yy = yy + 1) begin
                            for (int xx = 0; xx < X; xx = xx + 1) begin
                                acc_arr[yy][xx] <= '0;
                            end
                        end

                        for (int yy = 0; yy < Y; yy = yy + 1) begin
                            for (int xx = 0; xx < X; xx = xx + 1) begin
                                sim_a_pipe[yy][xx] <= '0;
                            end
                        end

                        for (int yy = 0; yy < Y; yy = yy + 1) begin
                            for (int xx = 0; xx < X; xx = xx + 1) begin
                                sim_b_pipe[yy][xx] <= '0;
                            end
                        end
                    end else if (en) begin
                        for (int yy = 0; yy < Y; yy = yy + 1) begin
                            for (int xx = 0; xx < X; xx = xx + 1) begin
                                acc_arr[yy][xx] <= fp32_fast_fma_bits(
                                    sim_a_at[yy][xx],
                                    sim_b_at[yy][xx],
                                    acc_arr[yy][xx]
                                );
                            end
                        end

                        for (int yy = 0; yy < Y; yy = yy + 1) begin
                            for (int xx = 0; xx < X; xx = xx + 1) begin
                                sim_a_pipe[yy][xx] <= sim_a_at[yy][xx];
                            end
                        end

                        for (int yy = 0; yy < Y; yy = yy + 1) begin
                            for (int xx = 0; xx < X; xx = xx + 1) begin
                                sim_b_pipe[yy][xx] <= sim_b_at[yy][xx];
                            end
                        end
                    end
                end
            end
        end else begin : gen_rtl_array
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
                .STAGES_MUL(FMA_PIPE_STAGES),
                .INTERMEDIATE_PIPELINE_STAGE(INTERMEDIATE_PIPELINE_STAGE),
                .ZERO_GATING_MULT(ZERO_GATING_MULT),
                .ZERO_GATING_ADD(ZERO_GATING_ADD),
                .ZD_LOOKAHEAD(ZD_LOOKAHEAD),
                .EXTRA_CSREG(EXTRA_CSREG)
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
        end
    endgenerate

endmodule
