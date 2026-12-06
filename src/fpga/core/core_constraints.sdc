#
# GP32 Analogue Pocket Timing Constraints
#
# Note: outclk[0] (clk_sys 66.67 MHz), outclk[1] (clk_sdram 66.67 MHz -90 deg),
#       outclk[2] (clk_vid 6.67 MHz), and outclk[3] (clk_vid_90 6.67 MHz +90 deg)
#       all derive from the SAME VCO and are synchronous to each other!
#       Only clk_74a, clk_74b, bridge_spiclk, and the PLL group are asynchronous.

set_clock_groups -asynchronous \
 -group { bridge_spiclk } \
 -group { clk_74a } \
 -group { clk_74b } \
 -group { \
    ic|mp1|mf_pllbase_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk \
    ic|mp1|mf_pllbase_inst|altera_pll_i|general[1].gpll~PLL_OUTPUT_COUNTER|divclk \
    ic|mp1|mf_pllbase_inst|altera_pll_i|general[2].gpll~PLL_OUTPUT_COUNTER|divclk \
    ic|mp1|mf_pllbase_inst|altera_pll_i|general[3].gpll~PLL_OUTPUT_COUNTER|divclk \
 }

# SDRAM I/O timing constraints (AS4C32M16MSA-6BIN @ 66.67 MHz, clk_sdram leads by -90 deg)
set_false_path -from [get_ports {dram_dq[*]}] -to [get_registers {*u_sdram*read_lo_half* *u_sdram*sdram_rdata*}] -hold
set_false_path -to [get_ports {dram_clk dram_cke dram_a[*] dram_ba[*] dram_dqm[*] dram_ras_n dram_cas_n dram_we_n dram_dq[*]}]

# Asynchronous video / audio / unused board I/O pins
set_false_path -to [get_ports {scal_vid[*] scal_clk scal_de scal_skip scal_vs scal_hs scal_audmclk scal_auddac scal_audlrck}]
