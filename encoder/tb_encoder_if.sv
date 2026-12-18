// tb_encoder_if.sv - quick sanity test (Questa/ModelSim/Xcelium/iverilog -g2012)
`timescale 1ns/1ps
module tb_encoder_if;
    logic clk = 0, rst_n = 0;
    logic a = 0, b = 0;
    logic [1:0] addr = 0; logic wr = 0; logic [31:0] wdata = 0, rdata;
    always #10 clk = ~clk;   // 50 MHz

    encoder_if dut (.clk, .rst_n, .enc_a(a), .enc_b(b),
                    .reg_addr(addr), .reg_wr(wr), .reg_wdata(wdata), .reg_rdata(rdata));

    // one quadrature "state step", holds 2 us (well above filter threshold)
    task automatic step_fwd(); // 00->01->11->10->00
        case ({a,b})
            2'b00: b = 1; 2'b01: a = 1; 2'b11: b = 0; 2'b10: a = 0;
        endcase
        #2000;
    endtask
    task automatic step_bwd();
        case ({a,b})
            2'b00: a = 1; 2'b10: b = 1; 2'b11: a = 0; 2'b01: b = 0;
        endcase
        #2000;
    endtask
    task automatic glitch_a(); a = ~a; #100; a = ~a; #2000; endtask // 100 ns < filter

    initial begin
        #100 rst_n = 1; #100;
        repeat (2400) step_fwd();               // one full revolution
        #200; addr = 0;
        $display("after 2400 fwd: count=%0d (expect 2400)", $signed(rdata));
        repeat (600) step_bwd();                // quarter turn back
        glitch_a(); glitch_a();                 // should be ignored
        #200;
        $display("after 600 bwd + glitches: count=%0d (expect 1800)", $signed(rdata));
        addr = 2; #1; $display("status=%b (bit1 err should be 0)", rdata[1:0]);
        addr = 1; wdata = 32'h1; wr = 1; #20; wr = 0; addr = 0; #40;
        $display("after clear: count=%0d (expect 0)", $signed(rdata));
        $finish;
    end
endmodule
