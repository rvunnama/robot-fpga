// encoder_if.sv
// One complete encoder channel: filters -> decoder -> 32-bit signed count
// register -> simple memory-mapped register interface.
//
// Register map (word offsets, 32-bit):
//   0x0 COUNT   R    signed 32-bit position count (2400 per wheel rev)
//   0x4 CTRL    W    bit0: write 1 = zero the COUNT (self-clearing)
//                    bit1: write 1 = clear sticky ERR flag
//   0x8 STATUS  R    bit0: last direction (1 = forward, 0 = backward)
//                    bit1: sticky ERR (illegal quadrature transition seen)
//   0xC FILTER  R/W  glitch filter threshold in clocks (default 16)
module encoder_if #(
    parameter FILT_W   = 8,
    parameter FILT_DEF = 16        // ~320 ns @ 50 MHz; tune to your clock
) (
    input  logic        clk,
    input  logic        rst_n,

    // Encoder pins
    input  logic        enc_a,
    input  logic        enc_b,

    // Register bus (generic; wrap to Avalon/AXI-Lite/Wishbone as needed)
    input  logic [1:0]  reg_addr,  // word address
    input  logic        reg_wr,
    input  logic [31:0] reg_wdata,
    output logic [31:0] reg_rdata
);
    logic a_f, b_f;
    logic step_up, step_down, dec_err;
    logic [FILT_W-1:0] filt_thresh;

    quad_filter #(.CNT_W(FILT_W)) u_fa (.clk, .rst_n, .threshold(filt_thresh), .din(enc_a), .dout(a_f));
    quad_filter #(.CNT_W(FILT_W)) u_fb (.clk, .rst_n, .threshold(filt_thresh), .din(enc_b), .dout(b_f));
    quad_decoder u_dec (.clk, .rst_n, .a(a_f), .b(b_f),
                        .step_up, .step_down, .err(dec_err));

    logic signed [31:0] count;
    logic dir_fwd, err_sticky;

    wire wr_ctrl   = reg_wr && (reg_addr == 2'd1);
    wire wr_filter = reg_wr && (reg_addr == 2'd3);
    wire clr_count = wr_ctrl && reg_wdata[0];
    wire clr_err   = wr_ctrl && reg_wdata[1];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count       <= '0;
            dir_fwd     <= 1'b1;
            err_sticky  <= 1'b0;
            filt_thresh <= FILT_W'(FILT_DEF);
        end else begin
            if (clr_count)          count <= '0;
            else if (step_up)       count <= count + 1;
            else if (step_down)     count <= count - 1;

            if (step_up)            dir_fwd <= 1'b1;
            else if (step_down)     dir_fwd <= 1'b0;

            if (dec_err)            err_sticky <= 1'b1;
            else if (clr_err)       err_sticky <= 1'b0;

            if (wr_filter)          filt_thresh <= reg_wdata[FILT_W-1:0];
        end
    end

    always_comb begin
        case (reg_addr)
            2'd0:    reg_rdata = count;
            2'd2:    reg_rdata = {30'b0, err_sticky, dir_fwd};
            2'd3:    reg_rdata = 32'(filt_thresh);
            default: reg_rdata = 32'b0;
        endcase
    end
endmodule
