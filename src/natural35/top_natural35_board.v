// Ten-track, 21-key performance using the existing four audio engines.
module top_natural35_board(
    input key0_n, key1_n, key2_n,
    inout [2:0] touch_scl, touch_sda,
    input uart_rx_pin, output uart_tx_pin,
    output led_data, led_clk, led_lat,
    output hp_bclk, hp_ws, hp_sd, pa_n,
    output ext_i2s_bclk, ext_i2s_lrck, ext_i2s_din, ext_i2s_mclk,
    output dbg_key, dbg_err, dbg_ref, dbg_lock, dbg_rst, dvi_dir_sel,
    input hdmi_clk,
    output tmds_clk_n_0, tmds_clk_p_0,
    output [2:0] tmds_d_n_0, tmds_d_p_0
);
    top_natural35 #(.TOUCH_PATCH(1),.TOUCH_AUDIO(1),.MATRIX32(1),.TOUCH_MENU(1),.TOUCH_FILM(1)) u_top(
        .key0_n(key0_n),.key1_n(key1_n),.key2_n(key2_n),
        .touch_scl(touch_scl),.touch_sda(touch_sda),
        .uart_rx_pin(uart_rx_pin),.uart_tx_pin(uart_tx_pin),
        .led_data(led_data),.led_clk(led_clk),.led_lat(led_lat),
        .hp_bclk(hp_bclk),.hp_ws(hp_ws),.hp_sd(hp_sd),.pa_n(pa_n),
        .ext_i2s_bclk(ext_i2s_bclk),.ext_i2s_lrck(ext_i2s_lrck),
        .ext_i2s_din(ext_i2s_din),.ext_i2s_mclk(ext_i2s_mclk),
        .dbg_key(dbg_key),.dbg_err(dbg_err),.dbg_ref(dbg_ref),.dbg_lock(dbg_lock),.dbg_rst(dbg_rst),
        .dvi_dir_sel(dvi_dir_sel),.hdmi_clk(hdmi_clk),
        .tmds_clk_n_0(tmds_clk_n_0),.tmds_clk_p_0(tmds_clk_p_0),
        .tmds_d_n_0(tmds_d_n_0),.tmds_d_p_0(tmds_d_p_0));
endmodule
