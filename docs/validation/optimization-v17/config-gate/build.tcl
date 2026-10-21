set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file top.v
add_file piano_config_rom.v
set_option -top_module config_bank
set_option -output_base_name config_bank
set_option -verilog_std v2001
run syn
