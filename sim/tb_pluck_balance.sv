`timescale 1ns/1ps
// Production synth routing, other timbres bit-exact vs frozen v8, and chords.
module tb_pluck_balance;
    reg clk=0,rst=1,ce=0;
    always #5 clk=~clk;
    reg [20:0] keys=0;
    reg [20:0] last_keys=0;
    reg [1:0] timbre=0;
    reg [2:0] volume=0;
    wire signed [15:0] pcm,old_pcm;
    wire valid,old_valid,clip,old_clip;
    synth21 #(.GAIN(3),.SHIFT(6)) dut(
        .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(volume),
        .pitch_bend(16'sd0),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
        .a_n(16'd0),.d_n(16'd0),.s_lv(16'hffff),.r_n(16'd0),
        .pcm(pcm),.valid(valid),.clip(clip));
    synth21_v8 #(.GAIN(3),.SHIFT(6)) ref_v8(
        .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(volume),
        .pitch_bend(16'sd0),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
        .a_n(16'd0),.d_n(16'd0),.s_lv(16'hffff),.r_n(16'd0),
        .pcm(old_pcm),.valid(old_valid),.clip(old_clip));
    integer frame,phase,scenario,t,checks=0,chord_samples=0,peak=0,v;
    integer new_clips=0,old_clips=0,wide_peak=0;
    always @(posedge clk) begin
        #1;
        if(!rst) begin
            if(valid!==old_valid) $fatal(1,"valid timing changed");
            if(valid) begin
                if((^pcm)===1'bx) $fatal(1,"unknown output t=%0d frame=%0d voices=%h old=%h",timbre,frame,dut.voices,ref_v8.voices);
                if(timbre!=2) begin
                    if(pcm!==old_pcm || clip!==old_clip) $fatal(1,"other timbre changed t=%0d",timbre);
                    checks=checks+1;
                end else begin
                    if(clip) new_clips=new_clips+1;
                    if(old_clip) old_clips=old_clips+1;
                    if(clip && (scenario==0 || volume==5))
                        $fatal(1,"six-note/default-volume chord clipped scenario=%0d frame=%0d",scenario,frame);
                    chord_samples=chord_samples+1;
                    v=$signed(pcm);if(v<0)v=-v;if(v>peak)peak=v;
                    v=$signed(dut.u_mix.scaled);if(v<0)v=-v;if(v>wide_peak)wide_peak=v;
                end
            end
        end
    end
    task reset;
        begin rst=1;ce=0;keys=0;volume=0;repeat(4) @(negedge clk);rst=0;end
    endtask
    task tick(input integer clocks);
        begin
            for(phase=0;phase<clocks;phase=phase+1) begin
                ce=(phase==0);@(negedge clk);
            end
        end
    endtask
    initial begin
        // Exercise every voice in each unchanged timbre at real CE cadence.
        for(t=0;t<4;t=t+1) if(t!=2) begin
            timbre=t;reset();volume=5;keys=21'h1fffff;
            for(frame=0;frame<128;frame=frame+1) begin
                if(frame==32) keys=21'h040810; // C3/C4/C5
                if(frame==64) keys=0;
                if(frame==80) keys=21'h1fffff;
                if(frame==96) volume=7;
                tick(1024);
            end
        end
        // Real full synth/mixer, max volume, simultaneous and staggered
        // six-note/21-note chords. First frame allows excitation RAM filling.
        timbre=2;
        for(scenario=0;scenario<5;scenario=scenario+1) begin
            reset();volume=(scenario==4) ? 5 : 7;last_keys=0;
            new_clips=0;old_clips=0;wide_peak=0;
            for(frame=0;frame<10240;frame=frame+1) begin
                if(frame==0) keys=(scenario==0) ? 21'h002952 : 21'h1fffff;
                if(scenario==2 && frame%512==0) keys=21'b1<<((frame/512)%21);
                if(scenario==3 && frame%512==0) keys=0;
                if(scenario==3 && frame%512==1) keys=21'h1fffff;
                if(frame==5120) keys=0;
                tick((frame==0 || (keys & ~last_keys)!=0) ? 1024 : 16);
                last_keys=keys;
            end
            $display("CHORD scenario=%0d volume=%0d v9_clipped=%0d v8_clipped=%0d v9_preclip_peak=%0d",scenario,volume,new_clips,old_clips,wide_peak);
        end
        $display("PASS tb_pluck_balance: other-timbre exact frames=%0d; pluck chord frames=%0d peak=%0d; no extra PCM latency",checks,chord_samples,peak);
        $finish;
    end
endmodule
