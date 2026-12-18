// pwm_gen.sv
// Signed-duty PWM core for one H-bridge motor driver (sign-magnitude drive).
//   duty > 0 : PWM on in1, in2 held low   (forward)
//   duty < 0 : PWM on in2, in1 held low   (reverse)
//   duty = 0 : both low                   (coast)
// Hardware-protection features:
//  * duty is only latched at the start of a PWM period (no runt pulses)
//  * |duty| is clamped to the period (can't exceed 100%)
//  * on a direction reversal the outputs go off for `deadtime` full PWM
//    periods first, so the bridge/motor never sees an instant polarity flip
//  * when `enable` is low everything is forced low and state is cleared
module pwm_gen #(
    parameter W = 16
) (
    input  logic                clk,
    input  logic                rst_n,
    input  logic                enable,
    input  logic signed [W-1:0] duty,       // counts of PWM period, signed
    input  logic [W-1:0]        period,     // PWM period in clocks
    input  logic [7:0]          deadtime,   // periods of "off" on reversal
    output logic                in1,
    output logic                in2,
    output logic                period_tick // 1-clk pulse at each period start
);
    logic [W-1:0] cnt, mag_l;
    logic         sign_l, cur_sign, have_dir;
    logic [7:0]   dead_left;

    wire [W-1:0] eff_period = (period == 0) ? W'(1) : period;

    // absolute value + clamp (extra bit so -32768 doesn't overflow)
    wire               new_sign = duty[W-1];
    wire [W:0]         abs_full = new_sign ? (~{duty[W-1], duty} + 1'b1) : {1'b0, duty};
    wire [W-1:0]       new_mag  = (abs_full > {1'b0, eff_period}) ? eff_period : abs_full[W-1:0];

    wire at_end = (cnt >= eff_period - 1'b1);
    assign period_tick = enable && at_end;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt <= '0; mag_l <= '0; sign_l <= 1'b0;
            cur_sign <= 1'b0; have_dir <= 1'b0; dead_left <= '0;
        end else if (!enable) begin
            cnt <= '0; mag_l <= '0; sign_l <= 1'b0;
            have_dir <= 1'b0; dead_left <= '0;
        end else begin
            if (at_end) begin
                cnt <= '0;
                if (dead_left != 0) begin                    // still in dead time
                    mag_l     <= '0;
                    dead_left <= dead_left - 1'b1;
                end else if (new_mag != 0 && have_dir && (new_sign != cur_sign)
                             && deadtime != 0) begin         // reversal requested
                    mag_l     <= '0;
                    dead_left <= deadtime - 1'b1;
                    cur_sign  <= new_sign;
                end else begin                               // normal update
                    mag_l  <= new_mag;
                    sign_l <= new_sign;
                    if (new_mag != 0) begin
                        cur_sign <= new_sign;
                        have_dir <= 1'b1;
                    end
                end
            end else begin
                cnt <= cnt + 1'b1;
            end
        end
    end

    wire on = enable && (cnt < mag_l);
    always_ff @(posedge clk or negedge rst_n) begin   // registered: glitch-free pins
        if (!rst_n) begin in1 <= 1'b0; in2 <= 1'b0; end
        else begin
            in1 <= on && !sign_l;
            in2 <= on &&  sign_l;
        end
    end
endmodule
