`timescale 1ns/1ps
// Top-level smoke test with vendor OSC, no external keyboard or touch slave.
module tb_touch_top;
    GSR GSR(.GSRI(1'b1));
    tri1 [2:0] scl,sda;
    wire bclk,lrck,sd,mclk;
    top dut(.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
        .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(1'b1),.uart_tx_pin(),
        .hp_bclk(),.hp_ws(),.hp_sd(),.pa_n(),
        .ext_i2s_bclk(bclk),.ext_i2s_lrck(lrck),.ext_i2s_din(sd),.ext_i2s_mclk(mclk),
        .dbg_key(),.dbg_err(),.dbg_ref(),.dbg_lock(),.dbg_rst(),
        .dvi_dir_sel(),.hdmi_clk(1'b0),.tmds_clk_n_0(),.tmds_clk_p_0(),.tmds_d_n_0(),.tmds_d_p_0());
    integer frames=0,mclk_edges=0;
    always @(posedge mclk) mclk_edges=mclk_edges+1;
    always @(negedge lrck) frames=frames+1;
    initial begin
        wait(!dut.rst);
        repeat(10) @(negedge lrck);
        if(dut.keys!==0 || dut.pcm!==0 || dut.fault) $fatal(1,"phantom keys/idle audio fault");
        @(negedge dut.clk); force dut.cmd_play_w=1;
        @(negedge dut.clk); release dut.cmd_play_w;
        wait(dut.pcm!=0);
        repeat(20) @(negedge lrck);
        if(!dut.auto_mode || dut.keys!==0 || dut.fault || mclk_edges<1000 || frames<30)
            $fatal(1,"autoplayer/PCM5102 clocks not preserved");
        $display("PASS top: no external keyboard, silent idle, score playback and external I2S clocks");
        $finish;
    end
    initial begin #10000000; $fatal(1,"top smoke timeout"); end
endmodule
