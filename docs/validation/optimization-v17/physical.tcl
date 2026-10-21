set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp_2026-optimized-v17/sim_out/v17-physical/pnr-p3-r0-20261021-151212/impl/gwsynthesis/synth21_touch_performance_v17.vg}
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp_2026-optimized-v17/constraints/neo31005.cst}
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp_2026-optimized-v17/constraints/audio.sdc}
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp_2026-optimized-v17/constraints/hdmi_capture.sdc}
set_option -top_module top_touch_performance
set_option -output_base_name synth21_touch_performance_v17
set_option -verilog_std v2001
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -timing_driven 1
set_option -place_option 3
set_option -route_option 0
run pnr
