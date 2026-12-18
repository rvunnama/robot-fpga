// quad_filter.sv
// Synchronizer + debounce/glitch filter for ONE encoder channel.
// The raw signal is async to the FPGA clock, so it goes through a 2-FF
// synchronizer first. The filtered output only changes after the synchronized
// input has held a new value for `threshold` consecutive clocks, so pulses
// shorter than that (noise, contact bounce) are rejected.
module quad_filter #(
    parameter CNT_W = 8
) (
    input  logic             clk,
    input  logic             rst_n,
    input  logic [CNT_W-1:0] threshold,   // clocks the input must be stable
    input  logic             din,         // raw async encoder pin
    output logic             dout         // clean, clock-synchronous
);
    logic sync_ff1, sync_ff2;
    logic [CNT_W-1:0] cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_ff1 <= 1'b0;
            sync_ff2 <= 1'b0;
            cnt      <= '0;
            dout     <= 1'b0;
        end else begin
            sync_ff1 <= din;
            sync_ff2 <= sync_ff1;

            if (sync_ff2 == dout) begin
                cnt <= '0;                       // no pending change
            end else if (cnt >= threshold) begin
                dout <= sync_ff2;                // stable long enough: accept
                cnt  <= '0;
            end else begin
                cnt <= cnt + 1'b1;               // change pending, keep timing
            end
        end
    end
endmodule
