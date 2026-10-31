set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp-1031-github-touch-studio/sim_out/physical-final-20261031-182247/synth_natural35_v40.vg}
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp-1031-github-touch-studio/constraints/neo31005.cst}
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp-1031-github-touch-studio/constraints/audio.sdc}
add_file {C:/Users/25364/Desktop/FPGA/FPGAcomp-1031-github-touch-studio/constraints/natural35_hdmi_capture.sdc}
set_option -top_module top_natural35_board
set_option -output_base_name synth_natural35_v40
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -timing_driven 1
set_option -place_option 4
set_option -route_option 0
set_option -route_maxfan 25
set_option -replicate_resources 1
run pnr
