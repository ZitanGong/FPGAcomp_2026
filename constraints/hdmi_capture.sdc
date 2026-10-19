# Same clock/CDC constraints as hdmi.sdc, under diagnostic wrapper u_top.
create_clock -name hdmi_clk -period 20 -waveform {0 10} [get_ports {hdmi_clk}]
create_clock -name pixel_clk -period 13.333 -waveform {0 6.667} [get_nets {u_top/u_scope/pixel_clk}]
create_clock -name pixel_clk_5x -period 2.6667 -waveform {0 1.3334} [get_nets {u_top/u_scope/pixel_clk_5x}]
set_false_path -from [get_regs {u_top/scope_toggle* u_top/scope_keys* u_top/scope_amp* u_top/timbre*}] -to [get_regs {u_top/u_scope/toggle_sync* u_top/u_scope/bar_level* u_top/u_scope/bar_top_r*}]
set_false_path -to [get_regs {u_top/u_scope/u_touch_snapshot/req_sync_0*}]
set_false_path -to [get_regs {u_top/u_scope/u_touch_snapshot/ack_sync_0*}]
set_false_path -from [get_regs {u_top/u_scope/u_touch_snapshot/held*}] -to [get_regs {u_top/u_scope/u_touch_snapshot/back*}]
# Preserve the existing OSER10 reset recovery checks; do not mask violations.
