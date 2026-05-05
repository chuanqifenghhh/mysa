module mysa_fp16_8x16 (
    input  logic          clk,
    input  logic          rst_n,
    input  logic          clear,
    input  logic          en,
    input  logic [127:0]  a_bus,
    input  logic [255:0]  b_bus,
    output logic [2047:0] acc_bus
);

    mysa_fp_array #(
        .X(16),
        .Y(8),
        .FP_W(16)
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
