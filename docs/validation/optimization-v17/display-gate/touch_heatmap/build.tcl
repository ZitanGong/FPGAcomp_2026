set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file design.v
set_option -top_module touch_heatmap
set_option -output_base_name touch_heatmap
set_option -verilog_std v2001
run syn
