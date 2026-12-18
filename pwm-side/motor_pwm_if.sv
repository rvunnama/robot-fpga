// motor_pwm_if.sv
// Register interface + safety watchdog around pwm_gen, one motor.
//
// Register map (word offsets, 32-bit):
//   0x00 DUTY     R/W  signed 16-bit. +N forward, -N reverse, range +/-PERIOD.
//                      PERIOD = 100% duty. Writing this "kicks" the watchdog.
//   0x04 CTRL     R/W  bit0 ENABLE (resets to 0 = motor off)
//                      bit1 write 1 = clear watchdog fault
//   0x08 STATUS   R    bit0 output active (enabled and no fault)
//                      bit1 WATCHDOG FAULT (sticky)
//   0x0C PERIOD   R/W  PWM period in clocks (default 2500 = 20 kHz @ 50 MHz)
//   0x10 DEADTIME R/W  off-periods inserted on direction reversal (default 1)
//   0x14 WDOG     R/W  watchdog timeout in PWM periods (default 2000 = 100 ms
//                      @ 20 kHz). 0 disables the watchdog.
// If the CPU stops writing DUTY for WDOG periods the motor is shut off until
// software clears the fault and enables again.
module motor_pwm_if #(
    parameter PERIOD_DEF = 2500,
    parameter DEAD_DEF   = 1,
    parameter WDOG_DEF   = 2000
) (
    input  logic        clk,
    input  logic        rst_n,

    input  logic [2:0]  reg_addr,   // word address
    input  logic        reg_wr,
    input  logic [31:0] reg_wdata,
    output logic [31:0] reg_rdata,

    output logic        in1,        // to H-bridge
    output logic        in2,
    output logic        drv_en      // to driver enable pin (if it has one)
);
    logic signed [15:0] duty_r;
    logic        enable_r, fault;
    logic [15:0] period_r, wdog_r, wdog_cnt;
    logic [7:0]  dead_r;
    logic        period_tick;

    wire wr_duty   = reg_wr && (reg_addr == 3'd0);
    wire wr_ctrl   = reg_wr && (reg_addr == 3'd1);
    wire wr_period = reg_wr && (reg_addr == 3'd3);
    wire wr_dead   = reg_wr && (reg_addr == 3'd4);
    wire wr_wdog   = reg_wr && (reg_addr == 3'd5);
    wire clr_fault = wr_ctrl && reg_wdata[1];

    wire enable_eff = enable_r && !fault;
    assign drv_en = enable_eff;

    pwm_gen #(.W(16)) u_pwm (
        .clk, .rst_n, .enable(enable_eff), .duty(duty_r),
        .period(period_r), .deadtime(dead_r),
        .in1, .in2, .period_tick);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            duty_r   <= '0;
            enable_r <= 1'b0;                 // motors OFF out of reset
            period_r <= 16'(PERIOD_DEF);
            dead_r   <= 8'(DEAD_DEF);
            wdog_r   <= 16'(WDOG_DEF);
            wdog_cnt <= '0;
            fault    <= 1'b0;
        end else begin
            if (wr_duty)   duty_r   <= reg_wdata[15:0];
            if (wr_ctrl)   enable_r <= reg_wdata[0];
            if (wr_period) period_r <= reg_wdata[15:0];
            if (wr_dead)   dead_r   <= reg_wdata[7:0];
            if (wr_wdog)   wdog_r   <= reg_wdata[15:0];

            // watchdog
            if (wr_duty || clr_fault) begin
                wdog_cnt <= '0;
                if (clr_fault) fault <= 1'b0;
            end else if (period_tick && wdog_r != 0 && !fault) begin
                wdog_cnt <= wdog_cnt + 1'b1;
                if (wdog_cnt + 1'b1 >= wdog_r) fault <= 1'b1;
            end
        end
    end

    always_comb begin
        case (reg_addr)
            3'd0:    reg_rdata = 32'(duty_r);                 // sign-extended
            3'd1:    reg_rdata = {31'b0, enable_r};
            3'd2:    reg_rdata = {30'b0, fault, enable_eff};
            3'd3:    reg_rdata = 32'(period_r);
            3'd4:    reg_rdata = 32'(dead_r);
            3'd5:    reg_rdata = 32'(wdog_r);
            default: reg_rdata = 32'b0;
        endcase
    end
endmodule
