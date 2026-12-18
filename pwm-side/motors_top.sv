// motors_top.sv - two motor PWM channels on one register bus.
//   Byte 0x00-0x1F : motor 0 (left)
//   Byte 0x20-0x3F : motor 1 (right)
module motors_top (
    input  logic        clk,
    input  logic        rst_n,
    output logic        m0_in1, m0_in2, m0_en,
    output logic        m1_in1, m1_in2, m1_en,

    input  logic [5:0]  bus_addr,   // byte address within block
    input  logic        bus_wr,
    input  logic [31:0] bus_wdata,
    output logic [31:0] bus_rdata
);
    logic [31:0] rd0, rd1;
    wire sel1 = bus_addr[5];

    motor_pwm_if u_m0 (.clk, .rst_n, .reg_addr(bus_addr[4:2]),
        .reg_wr(bus_wr && !sel1), .reg_wdata(bus_wdata), .reg_rdata(rd0),
        .in1(m0_in1), .in2(m0_in2), .drv_en(m0_en));

    motor_pwm_if u_m1 (.clk, .rst_n, .reg_addr(bus_addr[4:2]),
        .reg_wr(bus_wr && sel1), .reg_wdata(bus_wdata), .reg_rdata(rd1),
        .in1(m1_in1), .in2(m1_in2), .drv_en(m1_en));

    assign bus_rdata = sel1 ? rd1 : rd0;
endmodule
