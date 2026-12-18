// encoders_top.sv
// Two encoder channels (left/right wheel) on one register bus.
//   Byte 0x00-0x0F : encoder 0 (left)
//   Byte 0x10-0x1F : encoder 1 (right)
// Add this block's base address in your SoC address map; that base is what
// the Rust HAL will point a volatile pointer at.
module encoders_top (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        enc0_a, enc0_b,
    input  logic        enc1_a, enc1_b,

    input  logic [4:0]  bus_addr,   // byte address within block
    input  logic        bus_wr,
    input  logic [31:0] bus_wdata,
    output logic [31:0] bus_rdata
);
    logic [31:0] rdata0, rdata1;
    wire sel1 = bus_addr[4];

    encoder_if u_enc0 (.clk, .rst_n, .enc_a(enc0_a), .enc_b(enc0_b),
        .reg_addr(bus_addr[3:2]), .reg_wr(bus_wr && !sel1),
        .reg_wdata(bus_wdata), .reg_rdata(rdata0));

    encoder_if u_enc1 (.clk, .rst_n, .enc_a(enc1_a), .enc_b(enc1_b),
        .reg_addr(bus_addr[3:2]), .reg_wr(bus_wr && sel1),
        .reg_wdata(bus_wdata), .reg_rdata(rdata1));

    assign bus_rdata = sel1 ? rdata1 : rdata0;
endmodule
