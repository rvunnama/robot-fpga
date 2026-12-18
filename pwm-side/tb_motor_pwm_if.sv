// tb_motor_pwm_if.sv - quick sanity test (iverilog -g2012 / Questa / Xcelium)
`timescale 1ns/1ps
module tb_motor_pwm_if;
    logic clk = 0, rst_n = 0;
    logic [2:0] addr = 0; logic wr = 0; logic [31:0] wdata = 0, rdata;
    logic in1, in2, drv_en;
    always #10 clk = ~clk;

    motor_pwm_if #(.PERIOD_DEF(100), .DEAD_DEF(1), .WDOG_DEF(50)) dut (
        .clk, .rst_n, .reg_addr(addr), .reg_wr(wr), .reg_wdata(wdata),
        .reg_rdata(rdata), .in1, .in2, .drv_en);

    task automatic write(input [2:0] a, input [31:0] d);
        @(negedge clk); addr = a; wdata = d; wr = 1;
        @(negedge clk); wr = 0;
    endtask

    // count in1/in2 high clocks over N periods (period = 100 clocks)
    task automatic measure(input int periods, output int hi1, output int hi2);
        hi1 = 0; hi2 = 0;
        repeat (periods * 100) begin
            @(posedge clk); hi1 += in1; hi2 += in2;
        end
    endtask

    int h1, h2, both_low_periods;
    initial begin
        #100 rst_n = 1; #100;
        $display("reset: drv_en=%0b in1=%0b in2=%0b (all expect 0)", drv_en, in1, in2);

        write(3'd1, 32'h1);                    // enable
        write(3'd0, 32'd25);                   // +25% forward
        measure(2, h1, h2);                    // 1st period may be startup
        measure(10, h1, h2);
        $display("fwd 25%%: in1 high=%0d/1000 (expect ~250) in2=%0d (expect 0)", h1, h2);

        write(3'd0, 32'd5000);                 // way over 100% -> clamped
        measure(2, h1, h2); measure(10, h1, h2);
        $display("clamp: in1 high=%0d/1000 (expect ~1000)", h1);

        write(3'd0, -32'sd50);                 // reverse 50%: expect a dead period
        measure(1, h1, h2);
        $display("reversal dead period: in1=%0d in2=%0d (both expect ~0)", h1, h2);
        measure(10, h1, h2);
        $display("rev 50%%: in2 high=%0d/1000 (expect ~500) in1=%0d (expect 0)", h2, h1);

        // watchdog: stop writing DUTY, wait > 50 periods
        repeat (60*100) @(posedge clk);
        addr = 3'd2; #1;
        $display("watchdog: status=%b (expect fault bit1=1, active bit0=0)", rdata[1:0]);
        $display("outputs after fault: in1=%0b in2=%0b drv_en=%0b (expect 0)", in1, in2, drv_en);

        write(3'd1, 32'h3);                    // clear fault + enable
        addr = 3'd2; #1;
        $display("after clear: status=%b (expect 01)", rdata[1:0]);
        $finish;
    end
endmodule
