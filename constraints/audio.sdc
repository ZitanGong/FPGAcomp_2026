# The GW5AST OSC primitive supplies u_osc/OSCOUT.default_clk at 52.5 MHz;
# Gowin creates that base-clock constraint automatically.

# GAO TCK <= 20 MHz; independent of all processing clocks.
create_clock -name tck_pad_i -period 50.000 [get_ports {tck_pad_i}]
set_clock_groups -asynchronous -group [get_clocks {tck_pad_i}]

# GAO is a debug core and has its own TCK/system-clock crossing.
set_false_path -from [get_regs {gw_gao_inst_0/*}] -to [get_regs {gw_gao_inst_0/*}]

set_false_path -from [get_ports {key_in[*] key0_n key1_n key2_n}]
set_max_delay 100.000 -to [get_ports {shld key_clk hp_bclk hp_sd hp_ws ext_i2s_bclk ext_i2s_lrck ext_i2s_din ext_i2s_mclk dbg_key dbg_err dbg_ref pa_n dbg_rst dvi_dir_sel}]
set_min_delay 0.000 -to [get_ports {shld key_clk hp_bclk hp_sd hp_ws ext_i2s_bclk ext_i2s_lrck ext_i2s_din ext_i2s_mclk dbg_key dbg_err dbg_ref pa_n dbg_rst dvi_dir_sel}]
