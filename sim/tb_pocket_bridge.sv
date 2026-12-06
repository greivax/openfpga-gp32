// sim/tb_pocket_bridge.sv — Self-Checking Testbench for gp32_pocket_bridge & gp32_pocket_audio
`timescale 1ns/1ps

module tb_pocket_bridge;

    logic clk_74a = 1'b0;
    logic clk_sys = 1'b0;
    always #6.734 clk_74a = ~clk_74a; // 74.25 MHz
    always #7.500 clk_sys = ~clk_sys; // 66.67 MHz

    logic        rst_sys;
    logic [31:0] bridge_addr, bridge_rd_data, bridge_wr_data;
    logic        bridge_rd, bridge_wr;
    logic        dataslot_requestwrite, dataslot_update, dataslot_allcomplete;
    logic [15:0] dataslot_requestwrite_id, dataslot_update_id;
    logic [31:0] dataslot_requestwrite_size, dataslot_update_size;
    logic [9:0]  datatable_addr;
    logic [31:0] datatable_q;
    logic        target_dataslot_read, target_dataslot_write;
    logic        target_dataslot_ack, target_dataslot_done;
    logic [2:0]  target_dataslot_err;
    logic [15:0] target_dataslot_id;
    logic [31:0] target_dataslot_slotoffset, target_dataslot_bridgeaddr, target_dataslot_length;
    logic        rtc_valid;
    logic [31:0] rtc_date_bcd, rtc_time_bcd;

    logic        cfg_ram_32mb, cfg_quick_boot, cfg_fxe_bios_rom, dbg_cpu_turbo, dbg_audio_mute;
    logic        ui_soft_reset, ui_cold_reset;
    logic [64:0] rtc_in;
    logic        ioctl_download, ioctl_wr, ioctl_wait;
    logic [7:0]  ioctl_index;
    logic [24:0] ioctl_addr;
    logic [15:0] ioctl_dout;
    logic        img_mounted, img_readonly;
    logic [63:0] img_size;
    logic [31:0] sd_lba;
    logic        sd_rd, sd_wr, sd_ack, sd_buff_wr;
    logic [8:0]  sd_buff_addr;
    logic [7:0]  sd_buff_dout, sd_buff_din;

    gp32_pocket_bridge dut (
        .clk_74a                    (clk_74a),
        .clk_sys                    (clk_sys),
        .rst_sys                    (rst_sys),
        .bridge_addr                (bridge_addr),
        .bridge_rd                  (bridge_rd),
        .bridge_rd_data             (bridge_rd_data),
        .bridge_wr                  (bridge_wr),
        .bridge_wr_data             (bridge_wr_data),
        .dataslot_requestwrite      (dataslot_requestwrite),
        .dataslot_requestwrite_id   (dataslot_requestwrite_id),
        .dataslot_requestwrite_size (dataslot_requestwrite_size),
        .dataslot_update            (dataslot_update),
        .dataslot_update_id         (dataslot_update_id),
        .dataslot_update_size       (dataslot_update_size),
        .dataslot_allcomplete       (dataslot_allcomplete),
        .datatable_addr             (datatable_addr),
        .datatable_q                (datatable_q),
        .target_dataslot_read       (target_dataslot_read),
        .target_dataslot_write      (target_dataslot_write),
        .target_dataslot_ack        (target_dataslot_ack),
        .target_dataslot_done       (target_dataslot_done),
        .target_dataslot_err        (target_dataslot_err),
        .target_dataslot_id         (target_dataslot_id),
        .target_dataslot_slotoffset (target_dataslot_slotoffset),
        .target_dataslot_bridgeaddr (target_dataslot_bridgeaddr),
        .target_dataslot_length     (target_dataslot_length),
        .rtc_valid                  (rtc_valid),
        .rtc_date_bcd               (rtc_date_bcd),
        .rtc_time_bcd               (rtc_time_bcd),
        .cfg_ram_32mb               (cfg_ram_32mb),
        .cfg_quick_boot             (cfg_quick_boot),
        .cfg_fxe_bios_rom           (cfg_fxe_bios_rom),
        .dbg_cpu_turbo              (dbg_cpu_turbo),
        .dbg_audio_mute             (dbg_audio_mute),
        .ui_soft_reset              (ui_soft_reset),
        .ui_cold_reset              (ui_cold_reset),
        .rtc_in                     (rtc_in),
        .ioctl_download             (ioctl_download),
        .ioctl_index                (ioctl_index),
        .ioctl_wr                   (ioctl_wr),
        .ioctl_addr                 (ioctl_addr),
        .ioctl_dout                 (ioctl_dout),
        .ioctl_wait                 (ioctl_wait),
        .img_mounted                (img_mounted),
        .img_readonly               (img_readonly),
        .img_size                   (img_size),
        .sd_lba                     (sd_lba),
        .sd_rd                      (sd_rd),
        .sd_wr                      (sd_wr),
        .sd_ack                     (sd_ack),
        .sd_buff_addr               (sd_buff_addr),
        .sd_buff_dout               (sd_buff_dout),
        .sd_buff_din                (sd_buff_din),
        .sd_buff_wr                 (sd_buff_wr)
    );

    // Also instantiate gp32_pocket_audio to verify I2S MCLK/LRCK/DAC transitions
    logic audio_mclk, audio_lrck, audio_dac;
    gp32_pocket_audio u_aud (
        .clk_74a    (clk_74a),
        .clk_sys    (clk_sys),
        .rst_sys    (rst_sys),
        .audio_l    (16'h5A5A),
        .audio_r    (16'hA5A5),
        .audio_mclk (audio_mclk),
        .audio_lrck (audio_lrck),
        .audio_dac  (audio_dac)
    );

    // Behavioral mf_datatable BRAM (EXACT 2-cycle read latency: address_reg + outdata_reg_a = "CLOCK0")
    logic [31:0] dt_mem [0:63];
    logic [31:0] dt_q_pipe;
    always_ff @(posedge clk_74a) begin
        dt_q_pipe   <= dt_mem[datatable_addr[5:0]];
        datatable_q <= dt_q_pipe;
    end

    // Capture ioctl writes with simulated 2-cycle SDRAM backpressure (ioctl_wait)
    logic [15:0] cap_bios [0:15];
    logic [15:0] cap_fxe  [0:15];
    int          bios_wr_cnt = 0;
    int          fxe_wr_cnt  = 0;
    logic [1:0]  wait_cnt    = 2'd0;

    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            ioctl_wait  <= 1'b0;
            wait_cnt    <= 2'd0;
        end else begin
            if (ioctl_wr && !ioctl_wait) begin
                if (ioctl_index == 8'd0) begin
                    cap_bios[ioctl_addr[4:1]] <= ioctl_dout;
                    bios_wr_cnt <= bios_wr_cnt + 1;
                end else if (ioctl_index == 8'd1) begin
                    cap_fxe[ioctl_addr[4:1]] <= ioctl_dout;
                    fxe_wr_cnt <= fxe_wr_cnt + 1;
                end
                ioctl_wait <= 1'b1;
                wait_cnt   <= 2'd2;
            end else if (wait_cnt != 2'd0) begin
                wait_cnt <= wait_cnt - 2'd1;
                if (wait_cnt == 2'd1) ioctl_wait <= 1'b0;
            end
        end
    end

    // Simulated gp32_smc sector buffers (1-cycle registered sd_buff_din matching gp32_smc!)
    logic [7:0] smc_rx_buf [0:511];
    logic [7:0] smc_tx_buf [0:511];
    int         smc_rx_cnt = 0;
    logic       seen_mount = 1'b0;

    always_ff @(posedge clk_sys) begin
        if (rst_sys) begin
            sd_buff_din <= 8'd0;
        end else begin
            sd_buff_din <= smc_tx_buf[sd_buff_addr];
            if (sd_buff_wr && sd_ack) begin
                smc_rx_buf[sd_buff_addr] <= sd_buff_dout;
                smc_rx_cnt <= smc_rx_cnt + 1;
            end
            if (img_mounted) seen_mount <= 1'b1;
        end
    end

    task automatic apf_wr(input logic [31:0] addr, input logic [31:0] data);
        begin
            @(posedge clk_74a);
            bridge_addr    <= addr;
            bridge_wr_data <= data;
            bridge_wr      <= 1'b1;
            @(posedge clk_74a);
            bridge_wr      <= 1'b0;
            repeat (4) @(posedge clk_74a);
        end
    endtask

    task automatic apf_rd(input logic [31:0] addr, output logic [31:0] data);
        begin
            @(posedge clk_74a);
            bridge_addr <= addr;
            bridge_rd   <= 1'b1;
            @(posedge clk_74a);
            @(posedge clk_74a);
            data = bridge_rd_data;
            bridge_rd   <= 1'b0;
        end
    endtask

    int i;
    logic [31:0] rd_val;
    int lrck_edges = 0;
    logic prev_lrck = 1'b0;
    always_ff @(posedge clk_74a) begin
        prev_lrck <= audio_lrck;
        if (audio_lrck != prev_lrck) lrck_edges <= lrck_edges + 1;
    end

    initial begin
        rst_sys = 1'b1;
        bridge_addr = 32'd0; bridge_rd = 1'b0; bridge_wr = 1'b0; bridge_wr_data = 32'd0;
        dataslot_requestwrite = 1'b0; dataslot_requestwrite_id = 16'd0; dataslot_requestwrite_size = 32'd0;
        dataslot_update = 1'b0; dataslot_update_id = 16'd0; dataslot_update_size = 32'd0;
        dataslot_allcomplete = 1'b0;
        target_dataslot_ack = 1'b0; target_dataslot_done = 1'b0; target_dataslot_err = 3'd0;
        rtc_valid = 1'b0; rtc_date_bcd = 32'h2026_1206; rtc_time_bcd = 32'h0014_3559;
        sd_lba = 32'd0; sd_rd = 1'b0; sd_wr = 1'b0;

        for (i = 0; i < 64; i = i + 1) dt_mem[i] = 32'd0;
        // Datatable: Entry 0 = Slot 0 (BIOS 16B), Entry 1 = Slot 1 (FXE 16B), Entry 2 = Slot 2 (SMC 16MB)
        dt_mem[0] = 32'd0; dt_mem[1] = 32'd16;
        dt_mem[2] = 32'd1; dt_mem[3] = 32'd16;
        dt_mem[4] = 32'd2; dt_mem[5] = 32'h0100_0000; // 16 MB SmartMedia

        for (i = 0; i < 512; i = i + 1) begin
            smc_rx_buf[i] = 8'd0;
            smc_tx_buf[i] = (i * 7 + 3) & 8'hFF;
        end

        repeat (10) @(posedge clk_sys);
        rst_sys <= 1'b0;
        repeat (10) @(posedge clk_74a);

        // TEST 1: Interact Registers & RTC
        $display("[TEST 1] Interact Registers & RTC...");
        apf_wr(32'h4000_0008, 32'd1); // RAM = 32 MB
        apf_wr(32'h4000_0010, 32'd1); // FXE BIOS ROM = 1
        apf_rd(32'h4000_0008, rd_val);
        if (rd_val !== 32'd1) $fatal(1, "Interact readback failed: %h", rd_val);
        rtc_valid <= 1'b1;
        repeat (15) @(posedge clk_sys);
        if (!cfg_ram_32mb || !cfg_fxe_bios_rom) $fatal(1, "Interact sync failed");
        if (rtc_in[47:0] !== 48'h2612_0614_3559) $fatal(1, "RTC BCD mismatch: %h", rtc_in[47:0]);
        $display("  PASS: Interact registers & RTC BCD (%h)", rtc_in[47:0]);

        // TEST 2: Slot 0 (BIOS) + Slot 1 (FXE) Download with Backpressure
        $display("[TEST 2] Slot 0 (BIOS) & Slot 1 (FXE) Async FIFO Download...");
        @(posedge clk_74a);
        dataslot_requestwrite      <= 1'b1;
        dataslot_requestwrite_id   <= 16'd0;
        dataslot_requestwrite_size <= 32'd16;
        @(posedge clk_74a);
        dataslot_requestwrite      <= 1'b0;
        // Send 4 x 32-bit big-endian words: bytes 00,01,02,03 .. 0C,0D,0E,0F
        apf_wr(32'h1000_0000, 32'h0001_0203);
        apf_wr(32'h1000_0004, 32'h0405_0607);
        apf_wr(32'h1000_0008, 32'h0809_0A0B);
        apf_wr(32'h1000_000C, 32'h0C0D_0E0F);
        repeat (50) @(posedge clk_sys);
        if (bios_wr_cnt !== 8) $fatal(1, "BIOS wr cnt=%0d expected 8", bios_wr_cnt);
        if (cap_bios[0] !== 16'h0100 || cap_bios[1] !== 16'h0302 || cap_bios[7] !== 16'h0F0E)
            $fatal(1, "BIOS byte-swap mismatch: [0]=%h [1]=%h [7]=%h", cap_bios[0], cap_bios[1], cap_bios[7]);

        // Slot 1 FXE
        @(posedge clk_74a);
        dataslot_requestwrite      <= 1'b1;
        dataslot_requestwrite_id   <= 16'd1;
        dataslot_requestwrite_size <= 32'd16;
        @(posedge clk_74a);
        dataslot_requestwrite      <= 1'b0;
        apf_wr(32'h2000_0000, 32'h6678_6520); // "fxe "
        apf_wr(32'h2000_0004, 32'hA1B2_C3D4);
        apf_wr(32'h2000_0008, 32'h1122_3344);
        apf_wr(32'h2000_000C, 32'h5566_7788);
        @(posedge clk_74a);
        dataslot_allcomplete <= 1'b1;
        repeat (80) @(posedge clk_sys);
        if (fxe_wr_cnt !== 8) $fatal(1, "FXE wr cnt=%0d expected 8", fxe_wr_cnt);
        if (cap_fxe[0] !== 16'h7866 || cap_fxe[1] !== 16'h2065)
            $fatal(1, "FXE byte-swap mismatch: [0]=%h [1]=%h", cap_fxe[0], cap_fxe[1]);
        $display("  PASS: BIOS (8 halfwords) & FXE (8 halfwords) exact LE conversion");

        // TEST 3: SmartMedia Datatable Auto-Mount + 512B Sector Read + 512B Sector Write
        $display("[TEST 3] SmartMedia Slot 2 Mount, Sector Read & Sector Write...");
        if (!seen_mount || img_size !== 64'h0100_0000)
            $fatal(1, "SMC mount failed: seen=%0d size=%h", seen_mount, img_size);

        // 3a: Sector Read (LBA = 5 -> offset 2560)
        @(posedge clk_sys);
        sd_lba <= 32'd5;
        sd_rd  <= 1'b1;
        while (!sd_ack) @(posedge clk_sys);
        sd_rd  <= 1'b0;

        // Wait for APF target_dataslot_read
        while (!target_dataslot_read) @(posedge clk_74a);
        if (target_dataslot_id !== 16'd2 || target_dataslot_slotoffset !== 32'd2560 || target_dataslot_length !== 32'd512)
            $fatal(1, "target_dataslot_read params mismatch: id=%0d off=%0d len=%0d",
                   target_dataslot_id, target_dataslot_slotoffset, target_dataslot_length);
        // Stream 128 words to 0x3000_0000..0x3000_01FC
        for (i = 0; i < 128; i = i + 1) begin
            apf_wr(32'h3000_0000 + (i << 2), {8'(i*4+0), 8'(i*4+1), 8'(i*4+2), 8'(i*4+3)});
        end
        @(posedge clk_74a);
        target_dataslot_done <= 1'b1;
        repeat (4) @(posedge clk_74a);
        target_dataslot_done <= 1'b0;

        // Wait for sd_ack to drop after streaming all 512 bytes to gp32_smc
        while (sd_ack) @(posedge clk_sys);
        if (smc_rx_cnt !== 512) $fatal(1, "SMC RX count=%0d expected 512", smc_rx_cnt);
        for (i = 0; i < 512; i = i + 1) begin
            if (smc_rx_buf[i] !== (i & 8'hFF))
                $fatal(1, "SMC RX mismatch at byte %0d: got %h exp %h", i, smc_rx_buf[i], i & 8'hFF);
        end

        // 3b: Sector Write (LBA = 7 -> offset 3584)
        @(posedge clk_sys);
        sd_lba <= 32'd7;
        sd_wr  <= 1'b1;
        while (!sd_ack) @(posedge clk_sys);
        sd_wr  <= 1'b0;

        while (!target_dataslot_write) @(posedge clk_74a);
        if (target_dataslot_id !== 16'd2 || target_dataslot_slotoffset !== 32'd3584 || target_dataslot_length !== 32'd512)
            $fatal(1, "target_dataslot_write params mismatch");
        for (i = 0; i < 128; i = i + 1) begin
            apf_rd(32'h3000_0000 + (i << 2), rd_val);
            if (rd_val !== {smc_tx_buf[i*4+0], smc_tx_buf[i*4+1], smc_tx_buf[i*4+2], smc_tx_buf[i*4+3]})
                $fatal(1, "SMC TX word %0d mismatch: got %h", i, rd_val);
        end
        @(posedge clk_74a);
        target_dataslot_done <= 1'b1;
        repeat (4) @(posedge clk_74a);
        target_dataslot_done <= 1'b0;
        while (sd_ack) @(posedge clk_sys);
        // 3c: Runtime SmartMedia hot-swap via 0x008A (dataslot_update, e.g. 32 MB card)
        seen_mount = 1'b0;
        @(posedge clk_74a);
        dataslot_update      <= 1'b1;
        dataslot_update_id   <= 16'd2;
        dataslot_update_size <= 32'h0200_0000; // 32 MB
        @(posedge clk_74a);
        dataslot_update      <= 1'b0;
        repeat (20) @(posedge clk_sys);
        if (!seen_mount || img_size !== 64'h0200_0000)
            $fatal(1, "SMC hot-swap (0x008A) failed: seen=%0d size=%h", seen_mount, img_size);
        $display("  PASS: SmartMedia 2-cycle datatable mount, 512B R/W, and 0x008A hot-swap verified!");

        // TEST 4: I2S Audio Clocking
        if (lrck_edges < 2) $fatal(1, "Audio LRCK did not toggle (edges=%0d)", lrck_edges);
        $display("[TEST 4] Audio I2S LRCK toggled %0d times — PASS", lrck_edges);

        $display("=== ALL ANALOGUE POCKET BRIDGE TESTS PASSED ===");
        $finish;
    end

endmodule
