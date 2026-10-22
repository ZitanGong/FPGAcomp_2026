`timescale 1ns/1ps
// Real UART commands and fixed-key touch routing, compared sample-by-sample
// with the ORIGINAL repository synth/voice/ROM (full, uncompressed tables).
module tb_touch_velocity_audio;
    GSR GSR(.GSRI(1'b1));
    tri1 [2:0] scl,sda;
    reg rx=1;
    reg [20:0] logical_notes=0;
reg [167:0] logical_velocity={21{8'd128}};
function [167:0] expected_order(input [167:0] values);
 integer k,e;begin expected_order=0;for(k=0;k<21;k=k+1)begin
 e=(k/7)*7+(k%7<3 ? k%7+4 : k%7-3);expected_order[e*8 +: 8]=values[k*8 +: 8];end end
endfunction
wire [167:0] expected_velocity=dut.touch_active_q ? expected_order(logical_velocity) : {21{8'd128}};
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
        .key_vel(expected_velocity),.pcm(reference_pcm),.valid(reference_valid),.clip(reference_clip));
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
        // Unity compatibility test: publish matching velocity metadata too.
        force dut.patch_velocity=logical_velocity;
        wait(!dut.rst);frames(5);command(8'h02,1,2);
        for(style=0;style<4;style=style+1)begin
            command(8'h01,1,style);$display("PROGRESS dynamic style=%0d samples=%0d",style,checks);$fflush();
            if(dut.timbre!==style[1:0])$fatal(1,"BLE timbre command failed");
            for(note=0;note<21;note=note+1)begin
                @(negedge dut.clk);
                logical_velocity={21{8'd128}};logical_velocity[note*8 +: 8]=32+(note%7)*16;
                logical_notes=21'd1<<note;frames(4);
                if(dut.key_vel!==expected_velocity)$fatal(1,"per-key velocity byte order mismatch");
                if(dut.engine_gate!==engine_order(logical_notes))$fatal(1,"wrong voice for logical key %d",note);
                for(i=0;i<21;i=i+1)if(dut.u_core.u_synth.fcw[i]!==dut.base_fcw[i])$fatal(1,"voice pitch was rebound");
                // Changing contact intensity after onset must not change latched gain.
                logical_velocity={21{8'd32}};
                frames(48);logical_notes=0;frames(4);
            end
            for(i=0;i<21;i=i+1)logical_velocity[i*8 +: 8]=32+(i%7)*16;
            // Spread six-finger chord; all keys use independent voice states.
            logical_notes=(21'd1<<14)|(21'd1<<20)|(21'd1<<8)|(21'd1<<12)|(21'd1<<2)|(21'd1<<4);
            frames(40);
            if(dut.engine_gate!==engine_order(logical_notes))$fatal(1,"six-key chord collapsed");
            logical_notes=21'h1fffff;frames(32);
            if(dut.engine_gate!==21'h1fffff)$fatal(1,"21 independent gates unavailable");
            logical_notes=0;frames(4);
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
        $display("PASS dynamic touch velocity: 84 note/style combinations, six/21-note chords, fixed modal voice assignment, UART timbre/volume/manual/autoplay, %0d original-engine PCM samples identical",checks);
        $finish;
    end
    initial begin #170000000;$fatal(1,"performance audio timeout");end
endmodule
