# Same clock/CDC constraints as hdmi.sdc, under diagnostic wrapper u_top.
create_clock -name hdmi_clk -period 20 -waveform {0 10} [get_ports {hdmi_clk}]
create_clock -name pixel_clk -period 13.333 -waveform {0 6.667} [get_nets {u_top/u_scope/pixel_clk}]
create_clock -name pixel_clk_5x -period 2.6667 -waveform {0 1.3334} [get_nets {u_top/u_scope/pixel_clk_5x}]
set_false_path -from [get_regs {u_top/scope_toggle* u_top/scope_amp* u_top/timbre*}] -to [get_regs {u_top/u_scope/toggle_sync* u_top/u_scope/bar_level* u_top/u_scope/bar_top_r*}]
set_false_path -to [get_regs {u_top/u_scope/u_touch_snapshot/req_sync_0*}]
set_false_path -to [get_regs {u_top/u_scope/u_touch_snapshot/ack_sync_0*}]
set_false_path -to [get_regs {u_top/u_scope/u_wave/capture/sync_0*}]
# PCM is held for 1024 audio clocks. Capture follows the second toggle stage.
# Bound the bundled data to less than its two-pixel-clock settling window.
set_max_delay 20.000 -from [get_regs {u_top/u_scope/u_wave/capture/held*}] -to [get_regs {u_top/u_scope/u_wave/capture/samp*}]
set_false_path -from [get_regs {u_top/u_scope/u_touch_snapshot/held*}] -to [get_regs {u_top/u_scope/u_touch_snapshot/back*}]
# DIRECT_COMMIT mailbox: held is frozen before acknowledgement, followed by
# two ack synchronizer clocks and three settling clocks; commit is at frame
# start. Bound the data route to 20 ns, inside even two 75 MHz pixel clocks.
# This is a bundled-data constraint, not a cut of synchronous pixel logic.
set_max_delay 20.000 -from [get_regs {u_top/u_scope/u_touch_snapshot/held*}] -to [get_regs {u_top/u_scope/u_touch_snapshot/front*}]

# OSER10 RESET timing exception (2026-10-21 HDMI reset repair).
#
# Basis: UG304-1.3.5E "Arora V Programmable IO (GPIO) User Guide", section
# 4.3.5 OSER10, Table 4-37 lists RESET as "Asynchronous reset input signal,
# active-high". The vendor model in IDE/simlib/gw5a/prim_sim.v resets every
# serialiser state element from ~RESET asynchronously and contains its own
# FCLK release synchroniser (rstn_dsel), so the primitive has no recovery or
# removal requirement relative to FCLK. Gowin's DVI_TX IP and the Tang Mega
# 138K HDMI example drive this pin from a pixel-clock register as well.
#
# STA still builds recovery/removal endpoints on this pin against FCLK. With
# the routed clock tree of the v17 build the capture relation is one FCLK
# half period (1.333 ns), while pixel_clk reaches the launch register 1.535 ns
# later than pixel_clk_5x reaches the serializer (3.435 ns vs 1.900 ns of
# global-clock insertion delay). The check is therefore unclosable by any
# mapping: even a zero-delay launch register gives 1.333 - 1.535 - 0.171 =
# -0.373 ns, and the actual +0.331 ns tC2Q and 1.810 ns route give -2.514 ns.
# The old 375 MHz reset chain that was tried instead cannot close either
# (0.831 ns of route budget to reach this I/O cell) and historically produced
# no signal on this board.
#
# Scope: exactly the three serializer RESET pins. Clock definitions, clock
# groups, and every other OSER10 check (parallel data setup/hold against PCLK,
# FCLK pulse width, pixel_clk_5x behaviour) stay enabled; nothing else is
# excluded.
set_false_path -to [get_pins {u_top/u_scope/dvi_tx_top_inst/gen_enc[0].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET}]
set_false_path -to [get_pins {u_top/u_scope/dvi_tx_top_inst/gen_enc[1].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET}]
set_false_path -to [get_pins {u_top/u_scope/dvi_tx_top_inst/gen_enc[2].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET}]

# Live audio bitmap mailbox: only the first toggle synchronizer stages are
# asynchronous. Both second stages and all pixel/audio logic remain timed.
set_false_path -to [get_regs {u_top/u_scope/live_portrait.portrait/req1*}]
set_false_path -to [get_regs {u_top/u_scope/live_portrait.portrait/ack1*}]
# published_bank is held from request publication until the returned ack.
# The pixel domain samples it only after two request stages and frame commit.
set_max_delay 20.000 -from [get_regs {u_top/u_scope/live_portrait.portrait/published_bank*}] -to [get_regs {u_top/u_scope/live_portrait.portrait/front_bank*}]
