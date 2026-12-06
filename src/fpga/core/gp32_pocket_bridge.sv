// gp32_pocket_bridge.sv — Analogue Pocket APF Bridge Adapter for GP32_MiSTer
// Bridges:
//   1. Interact UI Registers (0x4000_00xx, clk_74a -> clk_sys)
//   2. BIOS (Slot 0 @ 0x10xx_xxxx) & FXE/GXB (Slot 1 @ 0x20xx_xxxx) -> gp32_ioctl_loader (async FIFO)
//   3. SmartMedia .smc (Slot 2, deferload @ 0x3000_0000..0x3000_01FC) <-> gp32_smc 512B sector interface
//   4. APF Real-Time Clock (0x0090 BCD) -> gp32_top.rtc_in[64:0]
`timescale 1ns/1ps

module gp32_pocket_bridge (
    input  logic        clk_74a,
    input  logic        clk_sys,
    input  logic        rst_sys,          // Synchronous reset in clk_sys domain (PLL unlock)

    // APF Bridge Bus (clk_74a domain, bridge_endian_little == 0 big-endian)
    input  logic [31:0] bridge_addr,
    input  logic        bridge_rd,
    output logic [31:0] bridge_rd_data,
    input  logic        bridge_wr,
    input  logic [31:0] bridge_wr_data,

    // APF Host Command Signals (clk_74a domain)
    input  logic        dataslot_requestwrite,
    input  logic [15:0] dataslot_requestwrite_id,
    input  logic [31:0] dataslot_requestwrite_size,
    input  logic        dataslot_update,
    input  logic [15:0] dataslot_update_id,
    input  logic [31:0] dataslot_update_size,
    input  logic        dataslot_allcomplete,

    // APF Datatable Read Port (clk_74a domain)
    output logic [9:0]  datatable_addr,
    input  logic [31:0] datatable_q,

    // APF Target Command Signals (clk_74a domain, for Slot 2 SmartMedia R/W)
    output logic        target_dataslot_read,
    output logic        target_dataslot_write,
    input  logic        target_dataslot_ack,
    input  logic        target_dataslot_done,
    input  logic [2:0]  target_dataslot_err,
    output logic [15:0] target_dataslot_id,
    output logic [31:0] target_dataslot_slotoffset,
    output logic [31:0] target_dataslot_bridgeaddr,
    output logic [31:0] target_dataslot_length,

    // APF Real-Time Clock (clk_74a domain)
    input  logic        rtc_valid,
    input  logic [31:0] rtc_date_bcd,     // 0xYYYYMMDD
    input  logic [31:0] rtc_time_bcd,     // 0x00HHMMSS (or [31:24]=wday on newer firmware)

    // Core Configuration & Resets (clk_sys domain)
    output logic        cfg_ram_32mb,
    output logic        cfg_quick_boot,
    output logic        cfg_fxe_bios_rom,
    output logic        dbg_cpu_turbo,
    output logic        dbg_audio_mute,
    output logic        ui_soft_reset,
    output logic        ui_cold_reset,
    output logic [64:0] rtc_in,

    // gp32_ioctl_loader Interface (clk_sys domain)
    output logic        ioctl_download,
    output logic [7:0]  ioctl_index,
    output logic        ioctl_wr,
    output logic [24:0] ioctl_addr,
    output logic [15:0] ioctl_dout,
    input  logic        ioctl_wait,

    // gp32_smc 512-Byte Sector Interface (clk_sys domain)
    output logic        img_mounted,
    output logic        img_readonly,
    output logic [63:0] img_size,
    input  logic [31:0] sd_lba,
    input  logic        sd_rd,
    input  logic        sd_wr,
    output logic        sd_ack,
    output logic [8:0]  sd_buff_addr,
    output logic [7:0]  sd_buff_dout,
    input  logic [7:0]  sd_buff_din,
    output logic        sd_buff_wr
);

    logic unused_err;
    assign unused_err = &{1'b0, target_dataslot_ack, target_dataslot_err, rtc_date_bcd[31:24], sd_lba[31:23]};

    // =========================================================================
    // 1. Interact UI Control Registers (0x4000_00xx in clk_74a)
    // =========================================================================
    logic        reg_ram_32mb     = 1'b0;
    logic        reg_quick_boot   = 1'b1;
    logic        reg_fxe_bios_rom = 1'b0;
    logic        reg_cpu_turbo    = 1'b0;
    logic        reg_audio_mute   = 1'b0;
    logic        soft_rst_tog_74  = 1'b0;
    logic        cold_rst_tog_74  = 1'b0;
    logic [31:0] interact_rdata;

    always_ff @(posedge clk_74a) begin
        if (bridge_wr && (bridge_addr[31:8] == 24'h4000_00)) begin
            case (bridge_addr[7:0])
                8'h00: if (bridge_wr_data != 32'd0) soft_rst_tog_74 <= ~soft_rst_tog_74; // Action: Soft Reset
                8'h04: if (bridge_wr_data != 32'd0) cold_rst_tog_74 <= ~cold_rst_tog_74; // Action: Cold Reset (Boot BIOS)
                8'h08: reg_ram_32mb     <= (bridge_wr_data != 32'd0);
                8'h0C: reg_quick_boot   <= (bridge_wr_data != 32'd0);
                8'h10: reg_fxe_bios_rom <= (bridge_wr_data != 32'd0);
                8'h14: reg_cpu_turbo    <= (bridge_wr_data != 32'd0);
                8'h18: reg_audio_mute   <= (bridge_wr_data != 32'd0);
                default: ;
            endcase
        end

        if (bridge_rd && (bridge_addr[31:8] == 24'h4000_00)) begin
            case (bridge_addr[7:0])
                8'h08: interact_rdata <= {31'd0, reg_ram_32mb};
                8'h0C: interact_rdata <= {31'd0, reg_quick_boot};
                8'h10: interact_rdata <= {31'd0, reg_fxe_bios_rom};
                8'h14: interact_rdata <= {31'd0, reg_cpu_turbo};
                8'h18: interact_rdata <= {31'd0, reg_audio_mute};
                default: interact_rdata <= 32'd0;
            endcase
        end
    end

    // Sync interact settings & reset toggles into clk_sys
    logic [4:0] cfg_s0, cfg_s1;
    logic       srst_s0, srst_s1, srst_prev;
    logic       crst_s0, crst_s1, crst_prev;
    logic [5:0] srst_cnt, crst_cnt;
    logic       ui_soft_reset_r, ui_cold_reset_r;

    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            cfg_s0          <= 5'b00010; // quick_boot=1 default
            cfg_s1          <= 5'b00010;
            srst_s0         <= 1'b0; srst_s1 <= 1'b0; srst_prev <= 1'b0; srst_cnt <= 6'd0;
            crst_s0         <= 1'b0; crst_s1 <= 1'b0; crst_prev <= 1'b0; crst_cnt <= 6'd0;
            ui_soft_reset_r <= 1'b0;
            ui_cold_reset_r <= 1'b0;
        end else begin
            cfg_s0 <= {reg_audio_mute, reg_cpu_turbo, reg_fxe_bios_rom, reg_quick_boot, reg_ram_32mb};
            cfg_s1 <= cfg_s0;

            srst_s0   <= soft_rst_tog_74;
            srst_s1   <= srst_s0;
            srst_prev <= srst_s1;
            if (srst_s1 != srst_prev) begin
                srst_cnt        <= 6'd32;
                ui_soft_reset_r <= 1'b1;
            end else if (srst_cnt != 6'd0) begin
                srst_cnt        <= srst_cnt - 6'd1;
                ui_soft_reset_r <= (srst_cnt != 6'd1);
            end else begin
                ui_soft_reset_r <= 1'b0;
            end

            crst_s0   <= cold_rst_tog_74;
            crst_s1   <= crst_s0;
            crst_prev <= crst_s1;
            if (crst_s1 != crst_prev) begin
                crst_cnt        <= 6'd32;
                ui_cold_reset_r <= 1'b1;
            end else if (crst_cnt != 6'd0) begin
                crst_cnt        <= crst_cnt - 6'd1;
                ui_cold_reset_r <= (crst_cnt != 6'd1);
            end else begin
                ui_cold_reset_r <= 1'b0;
            end
        end
    end

    assign cfg_ram_32mb     = cfg_s1[0];
    assign cfg_quick_boot   = cfg_s1[1];
    assign cfg_fxe_bios_rom = cfg_s1[2];
    assign dbg_cpu_turbo    = cfg_s1[3];
    assign dbg_audio_mute   = cfg_s1[4];
    assign ui_soft_reset    = ui_soft_reset_r;
    assign ui_cold_reset    = ui_cold_reset_r;

    // =========================================================================
    // 2. Real-Time Clock Bridge (clk_74a -> clk_sys)
    // =========================================================================
    logic        rtc_valid_prev_74 = 1'b0;
    logic        rtc_tog_74        = 1'b0;
    logic [63:0] rtc_lat_74        = 64'd0;

    always_ff @(posedge clk_74a) begin
        rtc_valid_prev_74 <= rtc_valid;
        if (rtc_valid && !rtc_valid_prev_74) begin
            rtc_tog_74 <= ~rtc_tog_74;
            // Format expected by s3c2400_misc_stubs:
            // [55:48]=wday, [47:40]=YY, [39:32]=MM, [31:24]=DD, [23:16]=HH, [15:8]=MM, [7:0]=SS
            rtc_lat_74 <= {
                8'd0,
                rtc_time_bcd[31:24],
                rtc_date_bcd[23:16],
                rtc_date_bcd[15:8],
                rtc_date_bcd[7:0],
                rtc_time_bcd[23:16],
                rtc_time_bcd[15:8],
                rtc_time_bcd[7:0]
            };
        end
    end

    logic        rtc_tog_s0, rtc_tog_s1, rtc_tog_prev;
    logic [64:0] rtc_sys_reg;

    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            rtc_tog_s0   <= 1'b0;
            rtc_tog_s1   <= 1'b0;
            rtc_tog_prev <= 1'b0;
            rtc_sys_reg  <= 65'd0;
        end else begin
            rtc_tog_s0   <= rtc_tog_74;
            rtc_tog_s1   <= rtc_tog_s0;
            rtc_tog_prev <= rtc_tog_s1;
            if (rtc_tog_s1 != rtc_tog_prev) begin
                rtc_sys_reg <= {~rtc_sys_reg[64], rtc_lat_74};
            end
        end
    end
    assign rtc_in = rtc_sys_reg;

    // =========================================================================
    // 3. BIOS (Slot 0 @ 0x10xx_xxxx) & FXE/GXB (Slot 1 @ 0x20xx_xxxx) Async FIFO
    //    64-entry Gray-coded dual-clock FIFO (64 x 60 bits: {slot_bit, addr[24:0], data[31:0], is_last_word, has_hi16})
    // =========================================================================
    localparam int FIFO_AW = 6; // 64 entries
    localparam int FIFO_DW = 58; // [57]=slot1, [56:32]=addr[24:0], [31:0]=data32(BE)

    logic [FIFO_DW-1:0] dl_fifo_mem [0:(1<<FIFO_AW)-1];
    logic [FIFO_AW:0]   wr_bin  = '0;
    logic [FIFO_AW:0]   wr_gray = '0;
    logic [FIFO_AW:0]   rd_gray_s0_74 = '0, rd_gray_s1_74 = '0;

    logic [FIFO_AW:0]   rd_bin, rd_gray;
    logic [FIFO_AW:0]   wr_gray_s0_sys, wr_gray_s1_sys;

    function automatic logic [FIFO_AW:0] bin2gray(input logic [FIFO_AW:0] b);
        bin2gray = b ^ (b >> 1);
    endfunction

    // Download metadata in clk_74a (per-slot requestwrite)
    logic        dl_slot_is_fxe_74 = 1'b0;
    logic [25:0] dl_slot_size_74   = 26'd0;
    logic        dl_start_tog_74   = 1'b0;
    logic        dl_end_tog_74     = 1'b0;
    logic        dl_active_74      = 1'b0;
    logic        ds_wr_prev_74     = 1'b0;
    logic        ds_all_prev_74    = 1'b0;

    logic        dl_fifo_wr_en;
    logic        dl_fifo_full;
    logic        is_bios_wr, is_fxe_wr;

    always_comb begin
        is_bios_wr    = bridge_wr && (bridge_addr[31:28] == 4'h1);
        is_fxe_wr     = bridge_wr && (bridge_addr[31:28] == 4'h2);
        dl_fifo_full  = (wr_gray == {~rd_gray_s1_74[FIFO_AW:FIFO_AW-1], rd_gray_s1_74[FIFO_AW-2:0]});
        dl_fifo_wr_en = (is_bios_wr || is_fxe_wr) && !dl_fifo_full;
    end

    always_ff @(posedge clk_74a) begin
        rd_gray_s0_74 <= rd_gray;
        rd_gray_s1_74 <= rd_gray_s0_74;

        ds_wr_prev_74  <= dataslot_requestwrite;
        ds_all_prev_74 <= dataslot_allcomplete;

        if (dataslot_requestwrite && !ds_wr_prev_74) begin
            if (dataslot_requestwrite_id == 16'd0 || dataslot_requestwrite_id == 16'd1) begin
                dl_slot_is_fxe_74 <= (dataslot_requestwrite_id == 16'd1);
                dl_slot_size_74   <= dataslot_requestwrite_size[25:0];
                dl_start_tog_74   <= ~dl_start_tog_74;
                dl_active_74      <= 1'b1;
            end
        end else if (dataslot_allcomplete && !ds_all_prev_74) begin
            if (dl_active_74) begin
                dl_end_tog_74 <= ~dl_end_tog_74;
                dl_active_74  <= 1'b0;
            end
        end

        if (dl_fifo_wr_en) begin
            dl_fifo_mem[wr_bin[FIFO_AW-1:0]] <= {is_fxe_wr, bridge_addr[24:0], bridge_wr_data};
            wr_bin  <= wr_bin + 1'b1;
            wr_gray <= bin2gray(wr_bin + 1'b1);
        end
    end

    // Read side of async FIFO in clk_sys -> feeds gp32_ioctl_loader (16-bit LE)
    typedef enum logic [2:0] {
        DL_IDLE,
        DL_WAIT_WORD,
        DL_SEND_LO,
        DL_SEND_HI,
        DL_FINISH_GAP
    } dl_state_t;

    dl_state_t          dl_state;
    logic               dl_fifo_empty;
    logic [FIFO_DW-1:0] dl_fifo_q;
    logic               dl_start_s0, dl_start_s1, dl_start_prev;
    logic               dl_end_s0, dl_end_s1, dl_end_prev;
    logic               dl_start_pend;
    logic               dl_end_pend;
    logic               dl_cur_is_fxe;
    logic [25:0]        dl_cur_size;
    logic [25:0]        dl_bytes_sent;
    logic [24:0]        dl_word_addr;
    logic [31:0]        dl_word_data;
    logic [3:0]         dl_gap_cnt;

    assign dl_fifo_empty = (rd_gray == wr_gray_s1_sys);

    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            wr_gray_s0_sys <= '0;
            wr_gray_s1_sys <= '0;
            rd_bin         <= '0;
            rd_gray        <= '0;
            dl_fifo_q      <= '0;
            dl_start_s0    <= 1'b0; dl_start_s1 <= 1'b0; dl_start_prev <= 1'b0;
            dl_end_s0      <= 1'b0; dl_end_s1   <= 1'b0; dl_end_prev   <= 1'b0;
            dl_start_pend  <= 1'b0;
            dl_end_pend    <= 1'b0;
            dl_cur_is_fxe  <= 1'b0;
            dl_cur_size    <= 26'd0;
            dl_bytes_sent  <= 26'd0;
            dl_word_addr   <= 25'd0;
            dl_word_data   <= 32'd0;
            dl_gap_cnt     <= 4'd0;
            dl_state       <= DL_IDLE;
            ioctl_download <= 1'b0;
            ioctl_index    <= 8'd0;
            ioctl_wr       <= 1'b0;
            ioctl_addr     <= 25'd0;
            ioctl_dout     <= 16'd0;
        end else begin
            wr_gray_s0_sys <= wr_gray;
            wr_gray_s1_sys <= wr_gray_s0_sys;

            dl_start_s0   <= dl_start_tog_74;
            dl_start_s1   <= dl_start_s0;
            dl_start_prev <= dl_start_s1;
            if (dl_start_s1 != dl_start_prev) dl_start_pend <= 1'b1;

            dl_end_s0   <= dl_end_tog_74;
            dl_end_s1   <= dl_end_s0;
            dl_end_prev <= dl_end_s1;
            if (dl_end_s1 != dl_end_prev) dl_end_pend <= 1'b1;

            // Default clear ioctl_wr once accepted (!ioctl_wait)
            if (ioctl_wr && !ioctl_wait) begin
                ioctl_wr <= 1'b0;
            end

            case (dl_state)
                DL_IDLE: begin
                    ioctl_download <= 1'b0;
                    ioctl_wr       <= 1'b0;
                    if (dl_start_pend) begin
                        dl_start_pend  <= 1'b0;
                        dl_end_pend    <= 1'b0;
                        dl_cur_is_fxe  <= dl_slot_is_fxe_74;
                        dl_cur_size    <= dl_slot_size_74;
                        dl_bytes_sent  <= 26'd0;
                        ioctl_index    <= dl_slot_is_fxe_74 ? 8'd1 : 8'd0;
                        ioctl_download <= (dl_slot_size_74 != 26'd0);
                        if (dl_slot_size_74 != 26'd0) begin
                            dl_state <= DL_WAIT_WORD;
                        end
                    end else if (!dl_fifo_empty) begin
                        // Fallback if bridge words arrive before requestwrite edge
                        dl_fifo_q      <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]];
                        rd_bin         <= rd_bin + 1'b1;
                        rd_gray        <= bin2gray(rd_bin + 1'b1);
                        dl_cur_is_fxe  <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]][57];
                        dl_cur_size    <= 26'h3FF_FFFF;
                        dl_bytes_sent  <= 26'd0;
                        ioctl_index    <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]][57] ? 8'd1 : 8'd0;
                        ioctl_download <= 1'b1;
                        dl_word_addr   <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]][56:32];
                        dl_word_data   <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]][31:0];
                        dl_state       <= DL_SEND_LO;
                    end
                end

                DL_WAIT_WORD: begin
                    ioctl_download <= 1'b1;
                    if (!dl_fifo_empty) begin
                        // Peek next word: if it belongs to a different slot, finish current slot first!
                        if (dl_fifo_mem[rd_bin[FIFO_AW-1:0]][57] != dl_cur_is_fxe) begin
                            ioctl_download <= 1'b0;
                            dl_gap_cnt     <= 4'd8;
                            dl_state       <= DL_FINISH_GAP;
                        end else begin
                            dl_fifo_q    <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]];
                            dl_word_addr <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]][56:32];
                            dl_word_data <= dl_fifo_mem[rd_bin[FIFO_AW-1:0]][31:0];
                            rd_bin       <= rd_bin + 1'b1;
                            rd_gray      <= bin2gray(rd_bin + 1'b1);
                            dl_state     <= DL_SEND_LO;
                        end
                    end else if ((dl_bytes_sent >= dl_cur_size) || dl_end_pend || dl_start_pend) begin
                        dl_end_pend    <= 1'b0;
                        ioctl_download <= 1'b0;
                        dl_gap_cnt     <= 4'd8;
                        dl_state       <= DL_FINISH_GAP;
                    end
                end

                DL_SEND_LO: begin
                    // Emit lower halfword {b1, b0} = {word[23:16], word[31:24]} at addr + 0
                    if (!ioctl_wr) begin
                        ioctl_wr   <= 1'b1;
                        ioctl_addr <= dl_word_addr;
                        ioctl_dout <= {dl_word_data[23:16], dl_word_data[31:24]};
                    end else if (!ioctl_wait) begin
                        ioctl_wr      <= 1'b0;
                        dl_bytes_sent <= dl_bytes_sent + 26'd2;
                        if ((dl_bytes_sent + 26'd2) < dl_cur_size) begin
                            dl_state <= DL_SEND_HI;
                        end else begin
                            dl_state <= DL_WAIT_WORD;
                        end
                    end
                end

                DL_SEND_HI: begin
                    // Emit upper halfword {b3, b2} = {word[7:0], word[15:8]} at addr + 2
                    if (!ioctl_wr) begin
                        ioctl_wr   <= 1'b1;
                        ioctl_addr <= dl_word_addr + 25'd2;
                        ioctl_dout <= {dl_word_data[7:0], dl_word_data[15:8]};
                    end else if (!ioctl_wait) begin
                        ioctl_wr      <= 1'b0;
                        dl_bytes_sent <= dl_bytes_sent + 26'd2;
                        dl_state      <= DL_WAIT_WORD;
                    end
                end

                DL_FINISH_GAP: begin
                    // Hold ioctl_download=0 for 8 cycles so gp32_ioctl_loader cleanly latches bios_loaded/gxb_loaded
                    ioctl_download <= 1'b0;
                    ioctl_wr       <= 1'b0;
                    if (dl_gap_cnt == 4'd0) begin
                        dl_state <= DL_IDLE;
                    end else begin
                        dl_gap_cnt <= dl_gap_cnt - 4'd1;
                    end
                end

                default: dl_state <= DL_IDLE;
            endcase
        end
    end

    logic unused_dl_q;
    assign unused_dl_q = &{1'b0, dl_fifo_q};

    // =========================================================================
    // 4. SmartMedia (.smc) Slot 2 Datatable Mount & 512-Byte Sector R/W Bridge
    //    Bridge window: 0x3000_0000 - 0x3000_01FC (128 x 32-bit words = 512 bytes)
    // =========================================================================
    // 512-byte SmartMedia sector buffers (Simple Dual-Port Mixed-Clock M10K: 1 write port, 1 read port each)
    // - sec_rd_ram: written by clk_74a (APF target_dataslot_read), read by clk_sys (gp32_smc)
    // - sec_wr_b0..3: written by clk_sys (gp32_smc), read by clk_74a (APF target_dataslot_write)
    logic [31:0] sec_rd_ram [0:127];
    logic [7:0]  sec_wr_b0  [0:127]; // byte % 4 == 0 (bridge[31:24])
    logic [7:0]  sec_wr_b1  [0:127]; // byte % 4 == 1 (bridge[23:16])
    logic [7:0]  sec_wr_b2  [0:127]; // byte % 4 == 2 (bridge[15:8])
    logic [7:0]  sec_wr_b3  [0:127]; // byte % 4 == 3 (bridge[7:0])

    logic [7:0]  sec_a0_q, sec_a1_q, sec_a2_q, sec_a3_q;
    logic [31:0] sec_rdata_74;
    logic        sec_wr_74;
    logic [6:0]  sec_waddr_74;

    assign sec_wr_74    = bridge_wr && (bridge_addr[31:9] == 23'h180000); // 0x3000_0000 .. 0x3000_01FF
    assign sec_waddr_74 = bridge_addr[8:2];
    assign sec_rdata_74 = {sec_a0_q, sec_a1_q, sec_a2_q, sec_a3_q};

    always_ff @(posedge clk_74a) begin
        if (sec_wr_74) begin
            sec_rd_ram[sec_waddr_74] <= bridge_wr_data;
        end
        sec_a0_q <= sec_wr_b0[sec_waddr_74];
        sec_a1_q <= sec_wr_b1[sec_waddr_74];
        sec_a2_q <= sec_wr_b2[sec_waddr_74];
        sec_a3_q <= sec_wr_b3[sec_waddr_74];
    end

    // Datatable scanner in clk_74a: finds Slot 2 size on dataslot_allcomplete, or updates on dataslot_update
    // NOTE: mf_datatable (altsyncram) has outdata_reg_a = "CLOCK0" -> 2-cycle read latency (W1 + W2)!
    typedef enum logic [2:0] {
        DT_IDLE,
        DT_READ_ID_W1,
        DT_READ_ID_W2,
        DT_CHECK_ID,
        DT_READ_SZ_W1,
        DT_READ_SZ_W2,
        DT_CAPTURE_SZ
    } dt_state_t;

    dt_state_t   dt_state       = DT_IDLE;
    logic [4:0]  dt_idx         = 5'd0;
    logic [31:0] smc_size_74    = 32'd0;
    logic        smc_mnt_tog_74 = 1'b0;
    logic        ds_upd_prev_74 = 1'b0;

    always_ff @(posedge clk_74a) begin
        ds_upd_prev_74 <= dataslot_update;

        if (dataslot_update && !ds_upd_prev_74 && (dataslot_update_id == 16'd2)) begin
            smc_size_74    <= dataslot_update_size;
            smc_mnt_tog_74 <= ~smc_mnt_tog_74;
            dt_state       <= DT_IDLE;
        end else begin
            case (dt_state)
                DT_IDLE: begin
                    datatable_addr <= 10'd0;
                    if (dataslot_allcomplete && !ds_all_prev_74) begin
                        dt_idx         <= 5'd0;
                        datatable_addr <= 10'd0;
                        dt_state       <= DT_READ_ID_W1;
                    end
                end
                DT_READ_ID_W1: begin
                    // Cycle 1: mf_datatable input address register latches datatable_addr
                    dt_state <= DT_READ_ID_W2;
                end
                DT_READ_ID_W2: begin
                    // Cycle 2: mf_datatable outdata_reg_a latches q_a
                    dt_state <= DT_CHECK_ID;
                end
                DT_CHECK_ID: begin
                    if (datatable_q[15:0] == 16'd2) begin
                        datatable_addr <= {4'd0, dt_idx, 1'b1};
                        dt_state       <= DT_READ_SZ_W1;
                    end else if (dt_idx == 5'd31) begin
                        dt_state <= DT_IDLE;
                    end else begin
                        dt_idx         <= dt_idx + 5'd1;
                        datatable_addr <= {4'd0, dt_idx + 5'd1, 1'b0};
                        dt_state       <= DT_READ_ID_W1;
                    end
                end
                DT_READ_SZ_W1: begin
                    dt_state <= DT_READ_SZ_W2;
                end
                DT_READ_SZ_W2: begin
                    dt_state <= DT_CAPTURE_SZ;
                end
                DT_CAPTURE_SZ: begin
                    smc_size_74    <= datatable_q;
                    smc_mnt_tog_74 <= ~smc_mnt_tog_74;
                    dt_state       <= DT_IDLE;
                end
                default: dt_state <= DT_IDLE;
            endcase
        end
    end

    // Sync SmartMedia mount pulse & size into clk_sys
    logic smc_mnt_s0, smc_mnt_s1, smc_mnt_prev;
    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            smc_mnt_s0   <= 1'b0;
            smc_mnt_s1   <= 1'b0;
            smc_mnt_prev <= 1'b0;
            img_mounted  <= 1'b0;
            img_readonly <= 1'b0;
            img_size     <= 64'd0;
        end else begin
            smc_mnt_s0   <= smc_mnt_tog_74;
            smc_mnt_s1   <= smc_mnt_s0;
            smc_mnt_prev <= smc_mnt_s1;
            img_mounted  <= (smc_mnt_s1 != smc_mnt_prev);
            img_readonly <= 1'b0;
            if (smc_mnt_s1 != smc_mnt_prev) begin
                img_size <= {32'd0, smc_size_74};
            end
        end
    end

    // Sector R/W FSM (clk_sys side <-> clk_74a target_dataslot_read/write)
    typedef enum logic [2:0] {
        SD_IDLE,
        SD_WAIT_APF_RD,
        SD_STREAM_TO_SMC,
        SD_READ_FROM_SMC,
        SD_WAIT_APF_WR,
        SD_DROP_ACK
    } sd_sys_state_t;

    sd_sys_state_t sd_sys_state;
    logic          apf_req_tog_sys;
    logic          apf_req_is_wr_sys;
    logic [22:0]   apf_req_lba_sys;
    logic          apf_done_s0_sys, apf_done_s1_sys;
    logic [8:0]    sec_byte_cnt;
    logic [1:0]    sec_rd_phase;
    logic [31:0]   sec_rd_word_q;
    logic          sec_sys_wr;
    logic [8:0]    sec_sys_addr;
    logic [7:0]    sec_sys_wdata;

    always_ff @(posedge clk_sys) begin
        sec_rd_word_q <= sec_rd_ram[sec_sys_addr[8:2]];
        if (sec_sys_wr) begin
            case (sec_sys_addr[1:0])
                2'd0: sec_wr_b0[sec_sys_addr[8:2]] <= sec_sys_wdata;
                2'd1: sec_wr_b1[sec_sys_addr[8:2]] <= sec_sys_wdata;
                2'd2: sec_wr_b2[sec_sys_addr[8:2]] <= sec_sys_wdata;
                2'd3: sec_wr_b3[sec_sys_addr[8:2]] <= sec_sys_wdata;
            endcase
        end
    end

    logic [7:0] sec_sys_rdata;
    logic [1:0] sec_rd_lane_d;
    always_comb begin
        case (sec_rd_lane_d)
            2'd0: sec_sys_rdata = sec_rd_word_q[31:24];
            2'd1: sec_sys_rdata = sec_rd_word_q[23:16];
            2'd2: sec_sys_rdata = sec_rd_word_q[15:8];
            2'd3: sec_sys_rdata = sec_rd_word_q[7:0];
        endcase
    end

    // clk_74a Target Command FSM
    typedef enum logic [1:0] {
        T_IDLE,
        T_PULSE_CMD,
        T_WAIT_DONE
    } t_state_t;

    t_state_t t_state         = T_IDLE;
    logic     apf_req_s0_74   = 1'b0;
    logic     apf_req_s1_74   = 1'b0;
    logic     apf_done_tog_74 = 1'b0;
    logic     t_done_prev_74  = 1'b0;
    logic [2:0] t_wait_cnt    = 3'd0;

    always_ff @(posedge clk_74a) begin
        apf_req_s0_74  <= apf_req_tog_sys;
        apf_req_s1_74  <= apf_req_s0_74;
        t_done_prev_74 <= target_dataslot_done;

        case (t_state)
            T_IDLE: begin
                target_dataslot_read  <= 1'b0;
                target_dataslot_write <= 1'b0;
                if (apf_req_s1_74 != apf_done_tog_74) begin
                    target_dataslot_id         <= 16'd2;
                    target_dataslot_slotoffset <= {apf_req_lba_sys, 9'd0};
                    target_dataslot_bridgeaddr <= 32'h3000_0000;
                    target_dataslot_length     <= 32'd512;
                    target_dataslot_read       <= ~apf_req_is_wr_sys;
                    target_dataslot_write      <=  apf_req_is_wr_sys;
                    t_wait_cnt                 <= 3'd4;
                    t_state                    <= T_PULSE_CMD;
                end
            end
            T_PULSE_CMD: begin
                // Hold rising edge for 4 cycles, then drop and wait for target_dataslot_done rising edge
                if (t_wait_cnt == 3'd0) begin
                    target_dataslot_read  <= 1'b0;
                    target_dataslot_write <= 1'b0;
                    t_state               <= T_WAIT_DONE;
                end else begin
                    t_wait_cnt <= t_wait_cnt - 3'd1;
                end
            end
            T_WAIT_DONE: begin
                if (target_dataslot_done && !t_done_prev_74) begin
                    apf_done_tog_74 <= apf_req_s1_74;
                    t_state         <= T_IDLE;
                end
            end
            default: t_state <= T_IDLE;
        endcase
    end

    // clk_sys Sector FSM driving gp32_smc
    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            sd_sys_state      <= SD_IDLE;
            apf_req_tog_sys   <= 1'b0;
            apf_req_is_wr_sys <= 1'b0;
            apf_req_lba_sys   <= 23'd0;
            apf_done_s0_sys   <= 1'b0;
            apf_done_s1_sys   <= 1'b0;
            sd_ack            <= 1'b0;
            sd_buff_addr      <= 9'd0;
            sd_buff_dout      <= 8'd0;
            sd_buff_wr        <= 1'b0;
            sec_byte_cnt      <= 9'd0;
            sec_rd_phase      <= 2'd0;
            sec_sys_wr        <= 1'b0;
            sec_sys_addr      <= 9'd0;
            sec_sys_wdata     <= 8'd0;
            sec_rd_lane_d     <= 2'd0;
        end else begin
            apf_done_s0_sys <= apf_done_tog_74;
            apf_done_s1_sys <= apf_done_s0_sys;
            sd_buff_wr      <= 1'b0;
            sec_sys_wr      <= 1'b0;

            case (sd_sys_state)
                SD_IDLE: begin
                    sd_ack <= 1'b0;
                    if (sd_rd && (img_size != 64'd0)) begin
                        sd_ack            <= 1'b1;
                        apf_req_is_wr_sys <= 1'b0;
                        apf_req_lba_sys   <= sd_lba[22:0];
                        apf_req_tog_sys   <= ~apf_req_tog_sys;
                        sd_sys_state      <= SD_WAIT_APF_RD;
                    end else if (sd_wr && (img_size != 64'd0)) begin
                        sd_ack            <= 1'b1;
                        apf_req_is_wr_sys <= 1'b1;
                        apf_req_lba_sys   <= sd_lba[22:0];
                        sec_byte_cnt      <= 9'd0;
                        sd_buff_addr      <= 9'd0;
                        sec_rd_phase      <= 2'd0;
                        sd_sys_state      <= SD_READ_FROM_SMC;
                    end
                end

                SD_WAIT_APF_RD: begin
                    sd_ack <= 1'b1;
                    if (apf_done_s1_sys == apf_req_tog_sys) begin
                        sec_byte_cnt <= 9'd0;
                        sec_sys_addr <= 9'd0;
                        sec_rd_phase <= 2'd0;
                        sd_sys_state <= SD_STREAM_TO_SMC;
                    end
                end

                SD_STREAM_TO_SMC: begin
                    // 2-cycle per byte: phase 0 reads sector RAM, phase 1 pulses sd_buff_wr while sd_ack=1
                    sd_ack <= 1'b1;
                    if (sec_rd_phase == 2'd0) begin
                        sec_rd_lane_d <= sec_byte_cnt[1:0];
                        sec_rd_phase  <= 2'd1;
                    end else begin
                        sd_buff_addr <= sec_byte_cnt;
                        sd_buff_dout <= sec_sys_rdata;
                        sd_buff_wr   <= 1'b1;
                        sec_rd_phase <= 2'd0;
                        if (sec_byte_cnt == 9'd511) begin
                            sd_sys_state <= SD_DROP_ACK;
                        end else begin
                            sec_byte_cnt <= sec_byte_cnt + 9'd1;
                            sec_sys_addr <= sec_byte_cnt + 9'd1;
                        end
                    end
                end

                SD_READ_FROM_SMC: begin
                    // 3-cycle per byte for gp32_smc registered M10K sd_buff_din:
                    // phase 0: present sd_buff_addr, phase 1: wait 1-cycle BRAM read, phase 2: capture sd_buff_din
                    sd_ack <= 1'b1;
                    if (sec_rd_phase == 2'd0) begin
                        sd_buff_addr <= sec_byte_cnt;
                        sec_rd_phase <= 2'd1;
                    end else if (sec_rd_phase == 2'd1) begin
                        sec_rd_phase <= 2'd2;
                    end else begin
                        sec_sys_wr    <= 1'b1;
                        sec_sys_addr  <= sec_byte_cnt;
                        sec_sys_wdata <= sd_buff_din;
                        sec_rd_phase  <= 2'd0;
                        if (sec_byte_cnt == 9'd511) begin
                            apf_req_tog_sys <= ~apf_req_tog_sys;
                            sd_sys_state    <= SD_WAIT_APF_WR;
                        end else begin
                            sec_byte_cnt <= sec_byte_cnt + 9'd1;
                            sd_buff_addr <= sec_byte_cnt + 9'd1;
                        end
                    end
                end

                SD_WAIT_APF_WR: begin
                    // Hold sd_ack=1 until APF commits sector to SD so gp32_smc waits before issuing next sector
                    sd_ack <= 1'b1;
                    if (apf_done_s1_sys == apf_req_tog_sys) begin
                        sd_sys_state <= SD_DROP_ACK;
                    end
                end

                SD_DROP_ACK: begin
                    sd_ack       <= 1'b0;
                    sd_sys_state <= SD_IDLE;
                end

                default: sd_sys_state <= SD_IDLE;
            endcase
        end
    end

    // Bridge Read Data Mux (0x3000_0000 sector buffer vs 0x4000_00xx interact registers)
    always_comb begin
        if (bridge_addr[31:28] == 4'h3) begin
            bridge_rd_data = sec_rdata_74;
        end else if (bridge_addr[31:28] == 4'h4) begin
            bridge_rd_data = interact_rdata;
        end else begin
            bridge_rd_data = 32'd0;
        end
    end

endmodule
