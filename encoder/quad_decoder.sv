// quad_decoder.sv
// x4 quadrature decoder. Every edge on A or B produces one count pulse, so a
// 600 P/R encoder gives 600 * 4 = 2400 counts per revolution
// (600 counts = quarter turn, matching the spec).
//
// Forward Gray sequence (A,B): 00 -> 01 -> 11 -> 10 -> 00
// Swap the A/B pins (or flip `step_up`/`step_down` in the register block)
// if "forward" ends up being the wrong way for the wheel mounting.
module quad_decoder (
    input  logic clk,
    input  logic rst_n,
    input  logic a,          // filtered
    input  logic b,          // filtered
    output logic step_up,    // 1-clk pulse: one count forward
    output logic step_down,  // 1-clk pulse: one count backward
    output logic err         // 1-clk pulse: illegal jump (both bits changed)
);
    logic [1:0] prev;
    logic [3:0] code;
    assign code = {prev, a, b};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prev      <= 2'b00;
            step_up   <= 1'b0;
            step_down <= 1'b0;
            err       <= 1'b0;
        end else begin
            prev      <= {a, b};
            step_up   <= 1'b0;
            step_down <= 1'b0;
            err       <= 1'b0;
            case (code)
                4'b0001, 4'b0111, 4'b1110, 4'b1000: step_up   <= 1'b1;
                4'b0010, 4'b1011, 4'b1101, 4'b0100: step_down <= 1'b1;
                4'b0011, 4'b0110, 4'b1100, 4'b1001: err       <= 1'b1; // skipped state
                default: ;                                              // no change
            endcase
        end
    end
endmodule
