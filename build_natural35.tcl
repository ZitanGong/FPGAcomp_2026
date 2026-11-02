set touch_patch_build 1
set touch_performance_build 1
set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0

add_file src/natural35/key_test_controller.v
add_file src/natural35/audio_lissajous.v
add_file src/natural35/ima_record_encoder.v
add_file src/natural35/performance_recorder.v
add_file src/natural35/audio_xy_telemetry.v
add_file src/natural35/practice_engine.v
add_file src/natural35/touch_menu.v
add_file src/natural35/envelope_plot.v
add_file src/natural35/menu_value.v
add_file src/natural35/touch_menu_hdmi.v
add_file src/natural35/natural35_note_tuning.v
add_file src/natural35/natural38_tuning_bank.v
add_file src/natural35/natural35_activity.v
add_file src/natural35/short_delay.v
add_file src/natural35/room_reverb.v
add_file src/natural35/natural35_adsr.v
add_file src/natural35/natural35_audio_core.v
add_file src/natural35/natural35_ble_link.v
add_file src/natural35/natural35_config_rom.v
add_file src/natural35/natural35_divbank.v
add_file src/natural35/natural35_expression.v
add_file src/natural35/organ_rub.v
add_file src/natural35/natural35_extra_config_rom.v
add_file src/natural35/natural35_extra_piano_bank.v
add_file src/natural35/natural35_extra_synth.v
add_file src/natural35/natural35_grid_hdmi.v
add_file src/natural35/natural35_keymap.v
add_file src/natural35/natural35_layout_adapter.v
add_file src/natural35/natural35_meter_hdmi.v
add_file src/natural35/natural35_mix.v
add_file src/natural35/natural35_peak_meter.v
add_file src/natural35/natural35_piano_bank.v
add_file src/natural35/natural35_scope_hdmi.v
add_file src/natural35/natural35_score_player.v
add_file src/natural35/natural35_synth.v
add_file src/natural35/natural35_voice.v
add_file src/natural35/natural35_wave_pair.v
add_file src/natural35/natural35_wave_rom.v
add_file src/natural35/natural38_mix.v
add_file src/natural35/top_natural35.v
add_file src/natural35/top_natural35_board.v
add_file src/natural35/natural38_piano_bank.v
add_file src/natural35/natural38_config_rom.v
add_file src/natural35/natural38_bend_bank.v
add_file src/audio_core.v
add_file src/top.v
add_file src/matrix32/matrix_keymap.v
add_file src/matrix32/matrix_allocator.v
add_file src/matrix32/shared_synth32.v
add_file src/matrix32/matrix_expression.v
add_file src/matrix32/matrix_grid_hdmi.v
add_file src/matrix32/sample_source_mux.v
add_file src/touch/touch_piano.v
add_file src/touch/touch_glide.v
add_file src/touch/touch_expression.v
add_file src/hdmi/touch_xy_view.v
add_file src/hdmi/pcm_capture.v
add_file src/hdmi/pcm_wave_hdmi.v
add_file src/synth/strike_gain.v
add_file src/touch/mpr121_bus_scan.v
add_file src/touch/touch_snapshot_cdc.v
add_file src/hdmi/touch_heatmap.v
add_file src/touch/i2c_reg.v
add_file src/touch/mpr121.v
add_file src/touch/touch_map.v
add_file src/touch/led595.v
add_file src/natural35/keyboard_led42.v
add_file src/touch/touch_led.v
add_file src/touch/touch_expr.v
add_file src/hdmi/touch_scope_hdmi.v
add_file src/hdmi/spectrum_scope_hdmi.v
add_file src/hdmi/video_timing_ctrl.v
add_file src/hdmi/gowin_pll_hdmi.v
add_file src/hdmi/dvi-tx/dvi_tx_top.v
add_file src/hdmi/dvi-tx/dvi_tx_tmds_enc.v
add_file src/hdmi/dvi-tx/dvi_tx_tmds_phy.v
add_file src/hdmi/dvi-tx/dvi_tx_clk_drv.v
add_file src/audio/i2s_tx.v
add_file src/audio/pt8211_tx.v
add_file src/clock/reset_sync.v
add_file src/key/key_filter.v
add_file src/key/scan165.v
add_file src/key/button_debounce.v
add_file src/key/key_long.v
add_file src/song/song_player.v
add_file src/uart/uart_rx.v
add_file src/uart/uart_tx.v
add_file src/uart/ble_link.v
add_file src/uart/spec_snapshot.v
add_file src/touch/touch_capture_uart.v
add_file src/top_touch_capture.v
add_file src/top_touch_patches.v
add_file src/top_touch_performance.v
add_file src/touch/touch_patch_cover.v
add_file src/touch/touch_patch_detector.v
add_file src/touch/touch_patch_tracks.v
add_file src/touch/touch_patch_input.v
add_file src/touch/touch_patch_frontend.v
add_file src/synth/adsr.v
add_file src/synth/div16.v
add_file src/synth/mix21.v
add_file src/synth/sine_rom.v
add_file src/synth/synth21.v
add_file src/synth/voice.v
add_file src/synth/piano_modal.v
add_file src/synth/piano_bank.v
add_file src/synth/piano_config_rom.v
add_file constraints/neo31005.cst
add_file constraints/audio.sdc
if {([info exists touch_capture_build] && $touch_capture_build) || ([info exists touch_patch_build] && $touch_patch_build)} {
    add_file constraints/natural35_hdmi_capture.sdc
} else {
    add_file constraints/hdmi.sdc
}
if {[info exists touch_performance_build] && $touch_performance_build} {
    set_option -top_module top_natural35_board
} elseif {[info exists touch_patch_build] && $touch_patch_build} {
    set_option -top_module top_touch_patches
} elseif {[info exists touch_capture_build] && $touch_capture_build} {
    set_option -top_module top_touch_capture
} else {
    set_option -top_module top
}
set_option -verilog_std v2001
if {[info exists touch_performance_build] && $touch_performance_build} {
    set_option -output_base_name synth_natural35_v40
} elseif {[info exists touch_patch_build] && $touch_patch_build} {
    set_option -output_base_name synth21_touch_patches_v15
} elseif {[info exists touch_capture_build] && $touch_capture_build} {
    set_option -output_base_name synth21_touch_capture_v13
} else {
    set_option -output_base_name synth21_touch_audio_integrated_v12
}
# PMOD0 IO0..IO3 share CPU/SSPI functions; release them after configuration.
# JTAG stays enabled, so SRAM/Flash programming remains available.
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -gen_text_timing_rpt 1
set_option -place_option 4
set_option -route_option 0
set_option -route_maxfan 25
set_option -replicate_resources 0
set ch [open constraints/neo31005.cst r]
set cst [read $ch]
close $ch
set used_pins [dict create]
foreach line [split $cst "\n"] {
    if {[regexp {^\s*IO_LOC\s+"([^"]+)"\s+([A-Z]+[0-9]+)\s*;} $line -> port pin]} {
        if {[dict exists $used_pins $pin]} {
            error "Pin conflict: $port and [dict get $used_pins $pin] both use $pin"
        }
        dict set used_pins $pin $port
    }
}
if {[info exists touch_incremental_pnr]} {
    set_option -inc_pnr $touch_incremental_pnr
}
if {[info exists touch_patch_syn_only] && $touch_patch_syn_only} {
    run syn
} elseif {[info exists touch_capture_pnr_only] && $touch_capture_pnr_only} {
    run pnr
} else {
    run all
}
