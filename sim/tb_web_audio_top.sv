`timescale 1ns/1ps
// Actual 115200 UART -> gate protocol -> registered top mux -> synth -> I2S.
module tb_web_audio_top;
    GSR GSR(.GSRI(1'b1));
    tri1 [2:0] scl,sda;
    reg rx=1;
    wire bclk,lrck,sd,mclk;
    top dut(.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
        .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(rx),.uart_tx_pin(),
        .hp_bclk(),.hp_ws(),.hp_sd(),.pa_n(),
        .ext_i2s_bclk(bclk),.ext_i2s_lrck(lrck),.ext_i2s_din(sd),.ext_i2s_mclk(mclk),
        .dbg_key(),.dbg_err(),.dbg_ref(),.dbg_lock(),.dbg_rst(),
        .dvi_dir_sel(),.hdmi_clk(1'b0),.tmds_clk_n_0(),.tmds_clk_p_0(),.tmds_d_n_0(),.tmds_d_p_0());
    integer frames=0,mclk_edges=0,nonzero=0;
    always @(posedge mclk) mclk_edges=mclk_edges+1;
    always @(negedge lrck) frames=frames+1;
    always @(posedge dut.clk) if(dut.valid && dut.pcm!=0) nonzero=nonzero+1;
    localparam real BIT_NS=8680.55;
    function [7:0] crc_step(input [7:0] c,input [7:0] b);
        integer k;
        begin
            crc_step=c^b;
            for(k=0;k<8;k=k+1) crc_step=crc_step[7] ? (crc_step<<1)^8'h07 : crc_step<<1;
        end
    endfunction
    task byte_tx(input [7:0] b);
        integer k;
        begin
            rx=0; #(BIT_NS);
            for(k=0;k<8;k=k+1) begin rx=b[k]; #(BIT_NS); end
            rx=1; #(BIT_NS);
        end
    endtask
    task command(input [7:0] cmd,input integer len,input [23:0] data);
        integer k; reg [7:0] crc,b;
        begin
            crc=crc_step(crc_step(0,cmd),len);
            byte_tx(8'ha5); byte_tx(cmd); byte_tx(len);
            for(k=0;k<len;k=k+1) begin
                b=data>>(8*k); byte_tx(b); crc=crc_step(crc,b);
            end
            byte_tx(crc);
            repeat(10) @(negedge dut.clk);
        end
    endtask
    initial begin
        wait(!dut.rst); repeat(10) @(negedge lrck);
        if(dut.keys!==0 || dut.pcm!==0 || dut.fault) $fatal(1,"idle audio fault");
        command(8'h01,1,2); // KS pluck
        if(dut.timbre!==2) $fatal(1,"UART timbre not routed");
        command(8'h0e,3,24'h040810); // C3/C4/C5
        repeat(30) @(negedge lrck);
        if(dut.engine_gate!==21'h040810 || dut.all_keys!==21'h040810 || nonzero<10 || dut.fault)
            $fatal(1,"manual chord did not reach PCM engine");
        command(8'h0e,3,0);
        if(dut.engine_gate!==0) $fatal(1,"note-off not routed");
        nonzero=0; repeat(30) @(negedge lrck);
        if(nonzero<10) $fatal(1,"note-off chopped KS tail");
        command(8'h03,0,0); repeat(30) @(negedge lrck);
        if(!dut.auto_mode || dut.keys!==0 || dut.fault) $fatal(1,"autoplay regression");
        command(8'h05,0,0); repeat(3) @(negedge lrck);
        if(dut.auto_mode || dut.engine_gate!==0 || mclk_edges<1000 || frames<100 || dut.fault)
            $fatal(1,"STOP or external I2S clocks failed");
        $display("PASS web audio top: actual UART, chord, PCM output, release tail, autoplay, STOP, PCM5102 clocks");
        $finish;
    end
    initial begin #15000000; $fatal(1,"web audio top timeout"); end
endmodule
