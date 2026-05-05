module mysa_fp32_8x16 (
    input  logic          clk,
    input  logic          rst_n,
    input  logic          clear,
    input  logic          en,
    input  logic [255:0]  a_bus,
    input  logic [511:0]  b_bus,
    output logic [4095:0] acc_bus
);

    mysa_fp_array #(
        .X(16),
        .Y(8),
        .FP_W(32)
    ) u_top (
        .clk(clk),
        .rst_n(rst_n),
        .clear(clear),
        .en(en),
        .a_bus(a_bus),
        .b_bus(b_bus),
        .acc_bus(acc_bus)
    );

endmodule
