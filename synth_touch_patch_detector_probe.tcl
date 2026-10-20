set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file src/touch/touch_patch_cover.v
add_file src/touch/touch_patch_detector.v
set_option -top_module touch_patch_detector
set_option -verilog_std v2001
set_option -output_base_name touch_patch_detector_v15probe
run syn
