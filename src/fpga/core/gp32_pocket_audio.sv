// gp32_pocket_audio.sv — 48 kHz 16-bit Signed Stereo I2S Bridge for Analogue Pocket
// Clocked synchronously on clk_74a (zero ripple clocks); handshake CDC from clk_sys.
`timescale 1ns/1ps

module gp32_pocket_audio (
    input  logic        clk_74a,
    input  logic        clk_sys,
    input  logic        rst_sys,
    input  logic [15:0] audio_l,
    input  logic [15:0] audio_r,

    output logic        audio_mclk,
    output logic        audio_lrck,
    output logic        audio_dac
);

    // -------------------------------------------------------------------------
    // Handshake CDC: clk_sys (66.67 MHz) -> clk_74a (74.25 MHz)
    // Captures latest 16-bit stereo sample cleanly without metastability tearing.
    // -------------------------------------------------------------------------
    logic [31:0] tx_sample_sys;
    logic        tx_req_sys;
    logic        tx_ack_s0, tx_ack_s1;

    logic        rx_req_s0, rx_req_s1;
    logic        rx_ack_74;
    logic [31:0] rx_sample_74;

    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            tx_sample_sys <= 32'd0;
            tx_req_sys    <= 1'b0;
            tx_ack_s0     <= 1'b0;
            tx_ack_s1     <= 1'b0;
        end else begin
            tx_ack_s0 <= rx_ack_74;
            tx_ack_s1 <= tx_ack_s0;
            if (tx_req_sys == tx_ack_s1) begin
                tx_sample_sys <= {audio_l, audio_r};
                tx_req_sys    <= ~tx_req_sys;
            end
        end
    end

    always_ff @(posedge clk_74a) begin
        rx_req_s0 <= tx_req_sys;
        rx_req_s1 <= rx_req_s0;
        if (rx_req_s1 != rx_ack_74) begin
            rx_sample_74 <= tx_sample_sys;
            rx_ack_74    <= rx_req_s1;
        end
    end

    // -------------------------------------------------------------------------
    // MCLK = 12.288 MHz (256 * 48 kHz), SCLK = 3.072 MHz, LRCK = 48 kHz
    // Fractional accumulator on clk_74a = 74.250 MHz (exact Analogue APF formula)
    // -------------------------------------------------------------------------
    localparam logic [21:0] CYCLE_48KHZ = 22'd245760; // 122880 * 2
    localparam logic [21:0] BASE_74M    = 22'd742500;

    logic [21:0] mclk_accum = 22'd0;
    logic [1:0]  sclk_div   = 2'd0;
    logic [4:0]  lrck_cnt   = 5'd0;
    logic [31:0] shift_reg  = 32'd0;
    logic        mclk_r     = 1'b0;
    logic        lrck_r     = 1'b0;
    logic        dac_r      = 1'b0;

    assign audio_mclk = mclk_r;
    assign audio_lrck = lrck_r;
    assign audio_dac  = dac_r;

    always_ff @(posedge clk_74a) begin
        if (mclk_accum + CYCLE_48KHZ >= BASE_74M) begin
            mclk_accum <= mclk_accum + CYCLE_48KHZ - BASE_74M;
            mclk_r     <= ~mclk_r;

            // Advance SCLK divider on rising edge of MCLK (mclk_r transitioning 0 -> 1)
            if (!mclk_r) begin
                sclk_div <= sclk_div + 2'd1;

                // Shift out I2S on falling edge of SCLK (sclk_div transitioning 3 -> 0)
                if (sclk_div == 2'd3) begin
                    dac_r    <= shift_reg[31];
                    lrck_cnt <= lrck_cnt + 5'd1;

                    if (lrck_cnt == 5'd31) begin
                        lrck_r <= ~lrck_r;
                        // Reload stereo sample at start of Left channel (lrck_r transitioning 1 -> 0?
                        // Analogue Pocket I2S: reload when !lrck_r transitions 0->1 -> right next, or
                        // matching Analogue reference sound_i2s: reload when ~lrck_r)
                        if (!lrck_r) begin
                            shift_reg <= rx_sample_74;
                        end
                    end else if (lrck_cnt < 5'd16) begin
                        shift_reg <= {shift_reg[30:0], 1'b0};
                    end
                end
            end
        end else begin
            mclk_accum <= mclk_accum + CYCLE_48KHZ;
        end
    end

endmodule
