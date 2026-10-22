set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file {D:/Users/new/Desktop/fpga/FPGAcomp_2026-main/FPGAcomp_2026-main/src/synth/strike_gain.v}
add_file {D:/Users/new/Desktop/fpga/FPGAcomp_2026-main/FPGAcomp_2026-main/sim_out/touch-velocity-v18/gain-probe/probe.v}
set_option -top_module velocity_gain_probe
set_option -output_base_name velocity_gain_probe
set_option -verilog_std v2001
run syn
