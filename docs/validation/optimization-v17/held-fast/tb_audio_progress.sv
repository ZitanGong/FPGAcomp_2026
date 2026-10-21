`timescale 1ns/1ps
// Real UART commands and fixed-key touch routing, compared sample-by-sample
// with the ORIGINAL repository synth/voice/ROM (full, uncompressed tables).
module tb_touch_style_held;
    GSR GSR(.GSRI(1'b1));
    tri1 [2:0] scl,sda;
    reg rx=1;
    reg [20:0] logical_notes=0;
    top #(.TOUCH_PATCH(1),.TOUCH_AUDIO(1)) dut(
        .key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
        .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(rx),.hdmi_clk(1'b0));
    wire signed [15:0] reference_pcm;
    wire reference_valid,reference_clip;
    reference_synth21 #(.SHIFT(6),.GAIN(3),.VEL_EN(1)) original_engine(
        .clk(dut.clk),.rst(dut.rst),.ce(dut.ce),.keys(dut.engine_gate),
        .timbre(dut.timbre),.volume(dut.volume),.pitch_bend(16'sd0),
        .cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
        .a_n(dut.u_core.a_cfg),.d_n(dut.u_core.d_cfg),
        .s_lv(dut.u_core.s_cfg),.r_n(dut.u_core.r_cfg),
        .key_vel({21{8'd128}}),.pcm(reference_pcm),.valid(reference_valid),.clip(reference_clip));
    integer checks=0,nonzero=0,style,note,i;
    integer gap=0;
    always @(posedge dut.clk)begin
        #1;
        if(!dut.rst)begin
            if(dut.valid!==reference_valid)$fatal(1,"PCM valid timing changed");
            if(dut.valid)begin
                if(dut.pcm!==reference_pcm)$fatal(1,"PCM differs from original engine style=%0d gate=%h got=%d expected=%d",dut.timbre,dut.engine_gate,dut.pcm,reference_pcm);
                checks=checks+1;if(dut.pcm!=0)nonzero=nonzero+1;
            end
            if(dut.ce && dut.engine_gate==0)gap=gap+1;
        end
    end
    function [20:0] engine_order(input [20:0] mask);
        integer k,e;
        begin
            engine_order=0;
            for(k=0;k<21;k=k+1)begin
                e=(k/7)*7+(k%7<3 ? k%7+4 : k%7-3);
                engine_order[e]=mask[k];
            end
        end
    endfunction
    task frames(input integer n);
        repeat(n)begin @(posedge dut.ce);@(negedge dut.ce);end
    endtask
    function [7:0] crc_step(input [7:0] c,input [7:0] b);
        integer k;
        begin crc_step=c^b;for(k=0;k<8;k=k+1)crc_step=crc_step[7] ? (crc_step<<1)^8'h07 : crc_step<<1;end
    endfunction
    task byte_tx(input [7:0] b);
        integer k;
        begin rx=0;#8680.55;for(k=0;k<8;k=k+1)begin rx=b[k];#8680.55;end rx=1;#8680.55;end
    endtask
    task command(input [7:0] cmd,input integer len,input [23:0] data);
        integer k;reg [7:0] crc,b;
        begin
            crc=crc_step(crc_step(0,cmd),len);byte_tx(8'ha5);byte_tx(cmd);byte_tx(len);
            for(k=0;k<len;k=k+1)begin b=data>>(8*k);byte_tx(b);crc=crc_step(crc,b);end
            byte_tx(crc);repeat(10)@(negedge dut.clk);
        end
    endtask
    initial begin
        $readmemh("rom/song_little_star.hex",dut.u_song0.mem);
$readmemh("rom/song_normal_no_more.hex",dut.u_song1.mem);
force dut.patch_notes=logical_notes;
        wait(!dut.rst);frames(5);command(8'h02,1,2);
        logical_notes=21'd1<<20;frames(16);
        for(style=0;style<4;style=style+1)begin
            command(8'h01,1,style); $display("PROGRESS style=%0d samples=%0d time=%0t",style,checks,$time);$fflush();frames(32);
            if(dut.timbre!==style[1:0] || dut.engine_gate!==engine_order(logical_notes))$fatal(1,"held-touch style switch failed");
        end
        logical_notes=21'd1<<20;frames(8);
        gap=0;command(8'h0e,3,24'h000001);frames(3);
        if(dut.touch_active_q || dut.engine_gate!==1 || gap<1)$fatal(1,"manual source takeover failed");
        command(8'h0e,3,0);frames(4);
        if(!dut.touch_active_q || dut.engine_gate!==engine_order(logical_notes))$fatal(1,"touch source did not recover");
        command(8'h03,0,0);frames(20);
        if(!dut.auto_mode || dut.touch_active_q)$fatal(1,"autoplay takeover failed");
        command(8'h05,0,0);frames(5);
        if(dut.auto_mode || !dut.touch_active_q || dut.engine_gate!==engine_order(logical_notes))$fatal(1,"STOP did not restore touch");
        logical_notes=0;frames(10);
        if(dut.engine_gate!==0 || nonzero<100 || dut.fault)$fatal(1,"release/audio/I2S fault");
        $display("PASS held-touch styles: four actual UART timbres while B5 held, manual/autoplay handoffs, %0d original-engine PCM samples identical",checks);
        $finish;
    end
    initial begin #170000000;$fatal(1,"performance audio timeout");end
endmodule
