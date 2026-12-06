//
// GP32 User Core Top-Level for Analogue Pocket (openFPGA)
// Instantiated by apf_top
//
`default_nettype none

module core_top (
    // Clock inputs 74.25 MHz (asynchronous)
    input   wire            clk_74a,
    input   wire            clk_74b,

    // Cartridge interface (unused)
    inout   wire    [7:0]   cart_tran_bank2,
    output  wire            cart_tran_bank2_dir,
    inout   wire    [7:0]   cart_tran_bank3,
    output  wire            cart_tran_bank3_dir,
    inout   wire    [7:0]   cart_tran_bank1,
    output  wire            cart_tran_bank1_dir,
    inout   wire    [7:4]   cart_tran_bank0,
    output  wire            cart_tran_bank0_dir,
    inout   wire            cart_tran_pin30,
    output  wire            cart_tran_pin30_dir,
    output  wire            cart_pin30_pwroff_reset,
    inout   wire            cart_tran_pin31,
    output  wire            cart_tran_pin31_dir,

    // Infrared (unused)
    input   wire            port_ir_rx,
    output  wire            port_ir_tx,
    output  wire            port_ir_rx_disable,

    // Link port (unused)
    inout   wire            port_tran_si,
    output  wire            port_tran_si_dir,
    inout   wire            port_tran_so,
    output  wire            port_tran_so_dir,
    inout   wire            port_tran_sck,
    output  wire            port_tran_sck_dir,
    inout   wire            port_tran_sd,
    output  wire            port_tran_sd_dir,

    // Cellular PSRAM 0 and 1 (unused)
    output  wire    [21:16] cram0_a,
    inout   wire    [15:0]  cram0_dq,
    input   wire            cram0_wait,
    output  wire            cram0_clk,
    output  wire            cram0_adv_n,
    output  wire            cram0_cre,
    output  wire            cram0_ce0_n,
    output  wire            cram0_ce1_n,
    output  wire            cram0_oe_n,
    output  wire            cram0_we_n,
    output  wire            cram0_ub_n,
    output  wire            cram0_lb_n,

    output  wire    [21:16] cram1_a,
    inout   wire    [15:0]  cram1_dq,
    input   wire            cram1_wait,
    output  wire            cram1_clk,
    output  wire            cram1_adv_n,
    output  wire            cram1_cre,
    output  wire            cram1_ce0_n,
    output  wire            cram1_ce1_n,
    output  wire            cram1_oe_n,
    output  wire            cram1_we_n,
    output  wire            cram1_ub_n,
    output  wire            cram1_lb_n,

    // SDRAM, 512 Mbit (64 MB) x16 (AS4C32M16MSA)
    output  wire    [12:0]  dram_a,
    output  wire    [1:0]   dram_ba,
    inout   wire    [15:0]  dram_dq,
    output  wire    [1:0]   dram_dqm,
    output  wire            dram_clk,
    output  wire            dram_cke,
    output  wire            dram_ras_n,
    output  wire            dram_cas_n,
    output  wire            dram_we_n,

    // SRAM, 1 Mbit x16 (unused)
    output  wire    [16:0]  sram_a,
    inout   wire    [15:0]  sram_dq,
    output  wire            sram_oe_n,
    output  wire            sram_we_n,
    output  wire            sram_ub_n,
    output  wire            sram_lb_n,

    // Dock VBlank
    input   wire            vblank,

    // Breakout UART / JTAG user pads / Aux I2C (unused)
    output  wire            dbg_tx,
    input   wire            dbg_rx,
    output  wire            user1,
    input   wire            user2,
    inout   wire            aux_sda,
    output  wire            aux_scl,
    output  wire            vpll_feed,

    // Video & Audio output to Aristotle scaler
    output  wire    [23:0]  video_rgb,
    output  wire            video_rgb_clock,
    output  wire            video_rgb_clock_90,
    output  wire            video_de,
    output  wire            video_skip,
    output  wire            video_vs,
    output  wire            video_hs,

    output  wire            audio_mclk,
    input   wire            audio_adc,
    output  wire            audio_dac,
    output  wire            audio_lrck,

    // APF Bridge bus (synchronous to clk_74a)
    output  wire            bridge_endian_little,
    input   wire    [31:0]  bridge_addr,
    input   wire            bridge_rd,
    output  reg     [31:0]  bridge_rd_data,
    input   wire            bridge_wr,
    input   wire    [31:0]  bridge_wr_data,

    // Controller data (clk_74a domain)
    input   wire    [31:0]  cont1_key,
    input   wire    [31:0]  cont2_key,
    input   wire    [31:0]  cont3_key,
    input   wire    [31:0]  cont4_key,
    input   wire    [31:0]  cont1_joy,
    input   wire    [31:0]  cont2_joy,
    input   wire    [31:0]  cont3_joy,
    input   wire    [31:0]  cont4_joy,
    input   wire    [15:0]  cont1_trig,
    input   wire    [15:0]  cont2_trig,
    input   wire    [15:0]  cont3_trig,
    input   wire    [15:0]  cont4_trig
);

    // =========================================================================
    // Unused Board Peripheral Tie-Offs
    // =========================================================================
    assign port_ir_tx              = 1'b0;
    assign port_ir_rx_disable      = 1'b1;
    assign bridge_endian_little    = 1'b0; // Big-endian APF bridge standard

    assign cart_tran_bank3         = 8'hzz;
    assign cart_tran_bank3_dir     = 1'b0;
    assign cart_tran_bank2         = 8'hzz;
    assign cart_tran_bank2_dir     = 1'b0;
    assign cart_tran_bank1         = 8'hzz;
    assign cart_tran_bank1_dir     = 1'b0;
    assign cart_tran_bank0         = 4'hf;
    assign cart_tran_bank0_dir     = 1'b1;
    assign cart_tran_pin30         = 1'b0;
    assign cart_tran_pin30_dir     = 1'bz;
    assign cart_pin30_pwroff_reset = 1'b0;
    assign cart_tran_pin31         = 1'bz;
    assign cart_tran_pin31_dir     = 1'b0;

    assign port_tran_so            = 1'bz;
    assign port_tran_so_dir        = 1'b0;
    assign port_tran_si            = 1'bz;
    assign port_tran_si_dir        = 1'b0;
    assign port_tran_sck           = 1'bz;
    assign port_tran_sck_dir       = 1'b0;
    assign port_tran_sd            = 1'bz;
    assign port_tran_sd_dir        = 1'b0;

    assign cram0_a     = 6'h0;
    assign cram0_dq    = 16'hzzzz;
    assign cram0_clk   = 1'b0;
    assign cram0_adv_n = 1'b1;
    assign cram0_cre   = 1'b0;
    assign cram0_ce0_n = 1'b1;
    assign cram0_ce1_n = 1'b1;
    assign cram0_oe_n  = 1'b1;
    assign cram0_we_n  = 1'b1;
    assign cram0_ub_n  = 1'b1;
    assign cram0_lb_n  = 1'b1;

    assign cram1_a     = 6'h0;
    assign cram1_dq    = 16'hzzzz;
    assign cram1_clk   = 1'b0;
    assign cram1_adv_n = 1'b1;
    assign cram1_cre   = 1'b0;
    assign cram1_ce0_n = 1'b1;
    assign cram1_ce1_n = 1'b1;
    assign cram1_oe_n  = 1'b1;
    assign cram1_we_n  = 1'b1;
    assign cram1_ub_n  = 1'b1;
    assign cram1_lb_n  = 1'b1;

    assign sram_a      = 17'h0;
    assign sram_dq     = 16'hzzzz;
    assign sram_oe_n   = 1'b1;
    assign sram_we_n   = 1'b1;
    assign sram_ub_n   = 1'b1;
    assign sram_lb_n   = 1'b1;

    assign dbg_tx      = 1'bZ;
    assign user1       = 1'bZ;
    assign aux_scl     = 1'bZ;
    assign vpll_feed   = 1'bZ;

    // =========================================================================
    // Fractional PLL (74.25 MHz -> 66.6667 MHz SoC/SDRAM + 6.6667 MHz Video)
    // =========================================================================
    wire clk_sys;
    wire clk_sdram;
    wire clk_vid;
    wire clk_vid_90;
    wire pll_core_locked;
    wire pll_core_locked_s;

    synch_3 s01 (pll_core_locked, pll_core_locked_s, clk_74a);

    mf_pllbase mp1 (
        .refclk   ( clk_74a ),
        .rst      ( 1'b0 ),
        .outclk_0 ( clk_sys ),
        .outclk_1 ( clk_sdram ),
        .outclk_2 ( clk_vid ),
        .outclk_3 ( clk_vid_90 ),
        .outclk_4 ( ),
        .locked   ( pll_core_locked )
    );

    // Drive external SDRAM clock through dedicated DDIO output buffer
    pin_ddio_clk u_sdram_clk_ddio (
        .datain_h ( 1'b1 ),
        .datain_l ( 1'b0 ),
        .outclock ( clk_sdram ),
        .dataout  ( dram_clk )
    );

    // =========================================================================
    // APF Bridge Command Handler (0xF8xx_xxxx)
    // =========================================================================
    wire        reset_n;
    wire [31:0] cmd_bridge_rd_data;
    wire [31:0] gp32_bridge_rd_data;

    always @(*) begin
        casex (bridge_addr)
            32'hF8xxxxxx: bridge_rd_data = cmd_bridge_rd_data;
            32'h3xxxxxxx,
            32'h4xxxxxxx: bridge_rd_data = gp32_bridge_rd_data;
            default:      bridge_rd_data = 32'd0;
        endcase
    end

    wire        status_boot_done  = pll_core_locked_s;
    wire        status_setup_done = pll_core_locked_s;
    wire        status_running    = reset_n;

    wire        dataslot_requestread;
    wire [15:0] dataslot_requestread_id;
    wire        dataslot_requestread_ack = 1'b1;
    wire        dataslot_requestread_ok  = 1'b1;

    wire        dataslot_requestwrite;
    wire [15:0] dataslot_requestwrite_id;
    wire [31:0] dataslot_requestwrite_size;
    wire        dataslot_requestwrite_ack = 1'b1;
    wire        dataslot_requestwrite_ok  = 1'b1;

    wire        dataslot_update;
    wire [15:0] dataslot_update_id;
    wire [31:0] dataslot_update_size;
    wire        dataslot_allcomplete;

    wire [31:0] rtc_epoch_seconds;
    wire [31:0] rtc_date_bcd;
    wire [31:0] rtc_time_bcd;
    wire        rtc_valid;

    wire        osnotify_inmenu;

    wire        target_dataslot_read;
    wire        target_dataslot_write;
    wire        target_dataslot_ack;
    wire        target_dataslot_done;
    wire [2:0]  target_dataslot_err;
    wire [15:0] target_dataslot_id;
    wire [31:0] target_dataslot_slotoffset;
    wire [31:0] target_dataslot_bridgeaddr;
    wire [31:0] target_dataslot_length;

    wire [9:0]  datatable_addr;
    wire [31:0] datatable_q;

    core_bridge_cmd icb (
        .clk                        ( clk_74a ),
        .reset_n                    ( reset_n ),

        .bridge_endian_little       ( bridge_endian_little ),
        .bridge_addr                ( bridge_addr ),
        .bridge_rd                  ( bridge_rd ),
        .bridge_rd_data             ( cmd_bridge_rd_data ),
        .bridge_wr                  ( bridge_wr ),
        .bridge_wr_data             ( bridge_wr_data ),

        .status_boot_done           ( status_boot_done ),
        .status_setup_done          ( status_setup_done ),
        .status_running             ( status_running ),

        .dataslot_requestread       ( dataslot_requestread ),
        .dataslot_requestread_id    ( dataslot_requestread_id ),
        .dataslot_requestread_ack   ( dataslot_requestread_ack ),
        .dataslot_requestread_ok    ( dataslot_requestread_ok ),

        .dataslot_requestwrite      ( dataslot_requestwrite ),
        .dataslot_requestwrite_id   ( dataslot_requestwrite_id ),
        .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
        .dataslot_requestwrite_ack  ( dataslot_requestwrite_ack ),
        .dataslot_requestwrite_ok   ( dataslot_requestwrite_ok ),

        .dataslot_update            ( dataslot_update ),
        .dataslot_update_id         ( dataslot_update_id ),
        .dataslot_update_size       ( dataslot_update_size ),
        .dataslot_allcomplete       ( dataslot_allcomplete ),

        .rtc_epoch_seconds          ( rtc_epoch_seconds ),
        .rtc_date_bcd               ( rtc_date_bcd ),
        .rtc_time_bcd               ( rtc_time_bcd ),
        .rtc_valid                  ( rtc_valid ),

        .savestate_supported        ( 1'b0 ),
        .savestate_addr             ( 32'd0 ),
        .savestate_size             ( 32'd0 ),
        .savestate_maxloadsize      ( 32'd0 ),
        .savestate_start            ( ),
        .savestate_start_ack        ( 1'b0 ),
        .savestate_start_busy       ( 1'b0 ),
        .savestate_start_ok         ( 1'b0 ),
        .savestate_start_err        ( 1'b0 ),
        .savestate_load             ( ),
        .savestate_load_ack         ( 1'b0 ),
        .savestate_load_busy        ( 1'b0 ),
        .savestate_load_ok          ( 1'b0 ),
        .savestate_load_err         ( 1'b0 ),

        .osnotify_inmenu            ( osnotify_inmenu ),

        .target_dataslot_read       ( target_dataslot_read ),
        .target_dataslot_write      ( target_dataslot_write ),
        .target_dataslot_getfile    ( 1'b0 ),
        .target_dataslot_openfile   ( 1'b0 ),
        .target_dataslot_ack        ( target_dataslot_ack ),
        .target_dataslot_done       ( target_dataslot_done ),
        .target_dataslot_err        ( target_dataslot_err ),
        .target_dataslot_id         ( target_dataslot_id ),
        .target_dataslot_slotoffset ( target_dataslot_slotoffset ),
        .target_dataslot_bridgeaddr ( target_dataslot_bridgeaddr ),
        .target_dataslot_length     ( target_dataslot_length ),
        .target_buffer_param_struct ( 32'd0 ),
        .target_buffer_resp_struct  ( 32'd0 ),

        .datatable_addr             ( datatable_addr ),
        .datatable_wren             ( 1'b0 ),
        .datatable_data             ( 32'd0 ),
        .datatable_q                ( datatable_q )
    );

    // =========================================================================
    // Reset, Controller & Menu-Pause Synchronizers (clk_74a -> clk_sys)
    // =========================================================================
    wire        reset_n_sys;
    wire        inmenu_sys;
    wire [15:0] cont1_key_sys;

    synch_3              s_rst_n ( reset_n,          reset_n_sys,   clk_sys );
    synch_3              s_menu  ( osnotify_inmenu,  inmenu_sys,    clk_sys );
    synch_3 #(.WIDTH(16)) s_pad  ( cont1_key[15:0],  cont1_key_sys, clk_sys );

    wire rst_mem_sys = ~pll_core_locked;

    // =========================================================================
    // GP32 APF Bridge Adapter (BIOS, FXE/GXB, SmartMedia .smc, Interact, RTC)
    // =========================================================================
    wire        cfg_ram_32mb;
    wire        cfg_quick_boot;
    wire        cfg_fxe_bios_rom;
    wire        dbg_cpu_turbo;
    wire        dbg_audio_mute;
    wire        ui_soft_reset;
    wire        ui_cold_reset;
    wire [64:0] rtc_in;

    wire        ioctl_download;
    wire [7:0]  ioctl_index;
    wire        ioctl_wr;
    wire [24:0] ioctl_addr;
    wire [15:0] ioctl_dout;
    wire        ioctl_wait;

    wire        img_mounted;
    wire        img_readonly;
    wire [63:0] img_size;
    wire [31:0] sd_lba;
    wire        sd_rd;
    wire        sd_wr;
    wire        sd_ack;
    wire [8:0]  sd_buff_addr;
    wire [7:0]  sd_buff_dout;
    wire [7:0]  sd_buff_din;
    wire [15:0] sd_buff_din16;
    wire        sd_buff_wr;

    gp32_pocket_bridge u_pocket_bridge (
        .clk_74a                    ( clk_74a ),
        .clk_sys                    ( clk_sys ),
        .rst_sys                    ( rst_mem_sys ),

        .bridge_addr                ( bridge_addr ),
        .bridge_rd                  ( bridge_rd ),
        .bridge_rd_data             ( gp32_bridge_rd_data ),
        .bridge_wr                  ( bridge_wr ),
        .bridge_wr_data             ( bridge_wr_data ),

        .dataslot_requestwrite      ( dataslot_requestwrite ),
        .dataslot_requestwrite_id   ( dataslot_requestwrite_id ),
        .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
        .dataslot_update            ( dataslot_update ),
        .dataslot_update_id         ( dataslot_update_id ),
        .dataslot_update_size       ( dataslot_update_size ),
        .dataslot_allcomplete       ( dataslot_allcomplete ),

        .datatable_addr             ( datatable_addr ),
        .datatable_q                ( datatable_q ),

        .target_dataslot_read       ( target_dataslot_read ),
        .target_dataslot_write      ( target_dataslot_write ),
        .target_dataslot_ack        ( target_dataslot_ack ),
        .target_dataslot_done       ( target_dataslot_done ),
        .target_dataslot_err        ( target_dataslot_err ),
        .target_dataslot_id         ( target_dataslot_id ),
        .target_dataslot_slotoffset ( target_dataslot_slotoffset ),
        .target_dataslot_bridgeaddr ( target_dataslot_bridgeaddr ),
        .target_dataslot_length     ( target_dataslot_length ),

        .rtc_valid                  ( rtc_valid ),
        .rtc_date_bcd               ( rtc_date_bcd ),
        .rtc_time_bcd               ( rtc_time_bcd ),

        .cfg_ram_32mb               ( cfg_ram_32mb ),
        .cfg_quick_boot             ( cfg_quick_boot ),
        .cfg_fxe_bios_rom           ( cfg_fxe_bios_rom ),
        .dbg_cpu_turbo              ( dbg_cpu_turbo ),
        .dbg_audio_mute             ( dbg_audio_mute ),
        .ui_soft_reset              ( ui_soft_reset ),
        .ui_cold_reset              ( ui_cold_reset ),
        .rtc_in                     ( rtc_in ),

        .ioctl_download             ( ioctl_download ),
        .ioctl_index                ( ioctl_index ),
        .ioctl_wr                   ( ioctl_wr ),
        .ioctl_addr                 ( ioctl_addr ),
        .ioctl_dout                 ( ioctl_dout ),
        .ioctl_wait                 ( ioctl_wait ),

        .img_mounted                ( img_mounted ),
        .img_readonly               ( img_readonly ),
        .img_size                   ( img_size ),
        .sd_lba                     ( sd_lba ),
        .sd_rd                      ( sd_rd ),
        .sd_wr                      ( sd_wr ),
        .sd_ack                     ( sd_ack ),
        .sd_buff_addr               ( sd_buff_addr ),
        .sd_buff_dout               ( sd_buff_dout ),
        .sd_buff_din                ( sd_buff_din ),
        .sd_buff_wr                 ( sd_buff_wr )
    );

    // =========================================================================
    // GP32 / Samsung S3C2400X01 Core (66.67 MHz, Streaming Portrait 240x320)
    // =========================================================================
    wire        gp32_ce_pix;
    wire [7:0]  gp32_r, gp32_g, gp32_b;
    wire        gp32_hs, gp32_vs, gp32_hblank, gp32_vblank;
    wire [15:0] gp32_audio_l, gp32_audio_r;
    wire        sdram_dqml, sdram_dqmh, sdram_ncs_unused;

    assign dram_dqm = {sdram_dqmh, sdram_dqml};

    // Glitch-free registered system reset in clk_sys (feeds gp32_clkgen async-assert synchronizer)
    reg gp32_rst_in_r = 1'b1;
    always @(posedge clk_sys) begin
        gp32_rst_in_r <= ~reset_n_sys | ui_soft_reset;
    end

    gp32_top #(
        .SDRAM_INIT_WAIT     ( 13334 ),  // 200.0 us at 66.6667 MHz
        .SDRAM_REFRESH       ( 520 ),    // 7.80 us at 66.6667 MHz
        .RTC_TICK_DIV        ( 520833 ), // 66.6667 MHz / 128 Hz
        .USE_ARM9            ( 1'b1 ),
        .ENABLE_IRAM_4000    ( 1'b0 ),   // Real S3C2400X01 Bank 0 alias
        .CLK_SYS_66M         ( 1'b1 ),   // 66.6667 MHz NCO & /10 ce_pix
        .NO_ROT_FB           ( 1'b1 ),   // 2-line ping-pong 240x320 streamer (rotated 270 deg in Pocket scaler)
        .ENABLE_DBG_OSD      ( 1'b0 ),   // Bypass MiSTer 320x240 HUD
        .COLD_RST_KEEPS_BIOS ( 1'b1 )    // "Cold Reset (Boot BIOS)" clears FXE override while preserving loaded BIOS
    ) u_gp32 (
        .clk_sys          ( clk_sys ),
        .rst_mem_in       ( rst_mem_sys ),
        .rst_in           ( gp32_rst_in_r ),

        .cfg_ram_32mb     ( cfg_ram_32mb ),
        .cfg_rot_mode     ( 2'b01 ),
        .cfg_quick_boot   ( cfg_quick_boot ),
        .cfg_fxe_bios_rom ( cfg_fxe_bios_rom ),

        .dbg_hud_mode     ( 2'b00 ),
        .dbg_test_pat     ( 1'b0 ),
        .dbg_cpu_turbo    ( dbg_cpu_turbo ),
        .dbg_cpu_pause    ( inmenu_sys ),
        .dbg_cpu_step     ( 1'b0 ),
        .dbg_audio_mute   ( dbg_audio_mute | inmenu_sys ),
        .dbg_cold_reset   ( ui_cold_reset ),

        .rtc_in           ( rtc_in ),

        // Analogue Pocket cont1_key -> GP32 active-high buttons
        .btn_up           ( cont1_key_sys[0] ),
        .btn_down         ( cont1_key_sys[1] ),
        .btn_left         ( cont1_key_sys[2] ),
        .btn_right        ( cont1_key_sys[3] ),
        .btn_a            ( cont1_key_sys[4] ),
        .btn_b            ( cont1_key_sys[5] ),
        .btn_l            ( cont1_key_sys[8] ),
        .btn_r            ( cont1_key_sys[9] ),
        .btn_start        ( cont1_key_sys[15] ),
        .btn_select       ( cont1_key_sys[14] ),

        .ioctl_download   ( ioctl_download ),
        .ioctl_index      ( ioctl_index ),
        .ioctl_wr         ( ioctl_wr ),
        .ioctl_addr       ( ioctl_addr ),
        .ioctl_dout       ( ioctl_dout ),
        .ioctl_wait       ( ioctl_wait ),

        .img_mounted      ( img_mounted ),
        .img_readonly     ( img_readonly ),
        .img_size         ( img_size ),
        .sd_lba           ( sd_lba ),
        .sd_rd            ( sd_rd ),
        .sd_wr            ( sd_wr ),
        .sd_ack           ( sd_ack ),
        .sd_buff_addr     ( sd_buff_addr ),
        .sd_buff_dout     ( sd_buff_dout ),
        .sd_buff_din      ( sd_buff_din ),
        .sd_buff_din16    ( sd_buff_din16 ),
        .sd_buff_wr       ( sd_buff_wr ),

        .ce_pix           ( gp32_ce_pix ),
        .vga_r            ( gp32_r ),
        .vga_g            ( gp32_g ),
        .vga_b            ( gp32_b ),
        .vga_hs           ( gp32_hs ),
        .vga_vs           ( gp32_vs ),
        .vga_hblank       ( gp32_hblank ),
        .vga_vblank       ( gp32_vblank ),

        .audio_l          ( gp32_audio_l ),
        .audio_r          ( gp32_audio_r ),

        .sdram_a          ( dram_a ),
        .sdram_ba         ( dram_ba ),
        .sdram_dq         ( dram_dq ),
        .sdram_dqml       ( sdram_dqml ),
        .sdram_dqmh       ( sdram_dqmh ),
        .sdram_nwe        ( dram_we_n ),
        .sdram_ncas       ( dram_cas_n ),
        .sdram_nras       ( dram_ras_n ),
        .sdram_ncs        ( sdram_ncs_unused ),
        .sdram_cke        ( dram_cke )
    );

    // =========================================================================
    // Video Output to Aristotle Scaler (6.6667 MHz, exact 1/10 synchronous PLL)
    // Native 240x320 Portrait; rotated 270 deg CW (90 deg CCW) in video.json
    // =========================================================================
    assign video_rgb_clock    = clk_vid;
    assign video_rgb_clock_90 = clk_vid_90;
    assign video_skip         = 1'b0;

    reg [23:0] vid_rgb_r;
    reg        vid_de_r;
    reg        vid_hs_r, vid_vs_r;
    reg        prev_hs_r, prev_vs_r;

    always @(posedge clk_vid) begin
        prev_hs_r <= gp32_hs;
        prev_vs_r <= gp32_vs;

        // 1-clock active-high rising-edge pulses as required by Aristotle scaler
        // (gp32_vs rises at hx=0, gp32_hs rises at hx=256 -> never coincide)
        vid_vs_r  <= gp32_vs && ~prev_vs_r;
        vid_hs_r  <= gp32_hs && ~prev_hs_r;
        vid_de_r  <= ~gp32_hblank && ~gp32_vblank;
        vid_rgb_r <= (~gp32_hblank && ~gp32_vblank) ? {gp32_r, gp32_g, gp32_b} : 24'd0;
    end

    assign video_rgb = vid_rgb_r;
    assign video_de  = vid_de_r;
    assign video_hs  = vid_hs_r;
    assign video_vs  = vid_vs_r;

    // =========================================================================
    // Audio I2S Output (48 kHz 16-bit Signed Stereo)
    // =========================================================================
    gp32_pocket_audio u_pocket_audio (
        .clk_74a    ( clk_74a ),
        .clk_sys    ( clk_sys ),
        .rst_sys    ( rst_mem_sys ),
        .audio_l    ( gp32_audio_l ),
        .audio_r    ( gp32_audio_r ),
        .audio_mclk ( audio_mclk ),
        .audio_lrck ( audio_lrck ),
        .audio_dac  ( audio_dac )
    );

endmodule
