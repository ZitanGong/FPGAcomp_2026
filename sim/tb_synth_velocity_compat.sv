`timescale 1ns/1ps
module tb_synth_velocity_compat;
    reg clk=0,rst=1,ce=0;
    always #5 clk=~clk;
    reg [20:0] keys=0;
    reg [1:0] timbre=0;
    reg [2:0] volume=0;
    wire signed [15:0] pcm,old_pcm;
    wire valid,old_valid,clip,old_clip;
    synth21 #(.GAIN(3),.SHIFT(6),.VEL_EN(1)) dut(
        .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(volume),
        .pitch_bend(16'sd512),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
        .a_n(16'd4),.d_n(16'd16),.s_lv(16'h9000),.r_n(16'd12),
        .pcm(pcm),.valid(valid),.clip(clip),.key_vel({21{8'd128}}));
    synth21_v9 #(.GAIN(3),.SHIFT(6)) ref_v9(
        .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(volume),
        .pitch_bend(16'sd512),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
        .a_n(16'd4),.d_n(16'd16),.s_lv(16'h9000),.r_n(16'd12),
        .pcm(old_pcm),.valid(old_valid),.clip(old_clip));
    integer frame,phase,t,checks=0;
    reg ref_valid_d=0,ref_clip_d=0;
    reg signed [15:0] ref_pcm_d=0;
    always @(posedge clk) begin
        ref_valid_d<=old_valid;ref_pcm_d<=old_pcm;ref_clip_d<=old_clip;
    end
    always @(posedge clk) begin
        #1;
        if(!rst) begin
            if(valid!==ref_valid_d) $fatal(1,"mixed valid timing changed");
            if(valid) begin
                if((^pcm)===1'bx || pcm!==ref_pcm_d || clip!==ref_clip_d)
                    $fatal(1,"mixed PCM/clip mismatch timbre=%0d frame=%0d",timbre,frame);
                checks=checks+1;
            end
        end
    end
    initial begin
        for(t=0;t<4;t=t+1) begin
            rst=1;ce=0;keys=0;volume=0;timbre=t;
            repeat(4) @(negedge clk);
            rst=0;volume=5;keys=21'h1fffff;
            for(frame=0;frame<128;frame=frame+1) begin
                if(frame==32) keys=21'h040810;
                if(frame==64) keys=0;
                if(frame==80) keys=21'h1fffff;
                if(frame==96) volume=7;
                for(phase=0;phase<1024;phase=phase+1) begin
                    ce=(phase==0);@(negedge clk);
                end
            end
        end
        if(checks!=512) $fatal(1,"missing mixed frames");
        $display("PASS velocity compatibility: 512 final mixed PCM frames exact vs v9 after one fabric-clock delay; four timbres, 21-note chords, release, retrigger, volume/clip, real CE=1024");
        $finish;
    end
endmodule
