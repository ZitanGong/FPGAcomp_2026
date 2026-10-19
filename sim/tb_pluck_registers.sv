`timescale 1ns/1ps
// Offline isolated-note measurement, not a realtime/top-level timing test.
// Functions are extracted verbatim from synth21.v by the Python runner.
module register_note #(
    parameter INDEX=0, D=195, S=8, NG=32768, PERIOD=16,
    N=266602, OFF=0, MIX_GAIN=3, MIX_SHIFT=6, VOLUME=5
)(input clk, rst, ce, gate, output reg done=0);
    wire signed [15:0] voice_pcm, mixed_pcm;
    wire voice_valid, mixed_valid, clip;
    wire [335:0] isolated = {{320{1'b0}},voice_pcm};
    voice #(.KS_DELAY(D),.KS_LOSS_SHIFT(S),.KS_NOTE_GAIN(NG)) dut(
        .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(2'd2),
        .pitch_bend(16'sd0),.fcw(32'd0),.piano_in(16'sd0),
        .a_n(16'd0),.d_n(16'd0),.s_lv(16'hffff),.r_n(16'd0),
        .pcm(voice_pcm),.valid(voice_valid));
    // Same production mixer, with the other 20 voices silent.
    mix21 #(.GAIN(MIX_GAIN),.SHIFT(MIX_SHIFT)) mixer(
        .clk(clk),.rst(rst),.valid(voice_valid),.pcm(isolated),
        .volume(3'(VOLUME)),.out(mixed_pcm),.done(mixed_valid),.clip(clip));
    integer fd, count=0;
    reg signed [15:0] paired_voice;
    string outdir, path;
    initial begin
        if(!$value$plusargs("OUT=%s",outdir)) $fatal(1,"missing +OUT");
        path=$sformatf("%s/note_%02d_off%0d_p%0d.bin",outdir,INDEX,OFF,PERIOD);
        fd=$fopen(path,"wb");
        if(!fd) $fatal(1,"cannot open %s",path);
    end
    always @(posedge clk) begin
        if(!rst && !done && ce && count>0 &&
           (dut.ks_filling || dut.ks_pending || dut.ks_feedback_v!=0))
            $fatal(1,"unfinished feedback/fill at CE note %0d",INDEX);
        #1;
        if(!rst && !done) begin
            if(voice_valid) paired_voice=voice_pcm;
            if(mixed_valid) begin
                if((^mixed_pcm)===1'bx || (^paired_voice)===1'bx || clip!==0)
                    $fatal(1,"unknown/clipped PCM note %0d",INDEX);
                // Little-endian signed16 interleaved [voice, final mixer].
                $fwrite(fd,"%c%c%c%c",paired_voice[7:0],paired_voice[15:8],
                           mixed_pcm[7:0],mixed_pcm[15:8]);
                count=count+1;
                if(count==N) begin
                    $fclose(fd); done=1;
                    $display("PASS register note=%0d off=%0d period=%0d samples=%0d",INDEX,OFF,PERIOD,count);
                end
            end
        end
    end
endmodule

module tb_pluck_registers;
    parameter PERIOD=16,N=266602,OFF=0,MIX_GAIN=3,MIX_SHIFT=6,VOLUME=5,FIRST=0,LAST=21;
    `include "pluck_register_functions.vh"
    reg clk=0,rst=1,ce=0,gate=1;
    always #5 clk=~clk;
    wire [20:0] done;
    genvar g;
    generate for(g=0;g<21;g=g+1) begin: NOTE
      if(g>=FIRST && g<LAST) begin: ENABLED
        register_note #(.INDEX(g),.D(ks_delay(g)),.S(ks_loss_shift(g)),.NG(ks_note_gain(g)),
            .PERIOD(PERIOD),.N(N),.OFF(OFF),.MIX_GAIN(MIX_GAIN),.MIX_SHIFT(MIX_SHIFT),.VOLUME(VOLUME))
            test_note(clk,rst,ce,gate,done[g]);
      end else begin: DISABLED
        assign done[g]=1'b1;
      end
    end endgenerate
    integer frame, phase, gap;
    initial begin
        if(PERIOD<16) $fatal(1,"need >=16 clocks for voice + mixer pipeline");
        repeat(4) @(negedge clk);
        rst=0;
        for(frame=0;frame<N;frame=frame+1) begin
            // First frame retains 1024 clocks: even the longest fill finishes.
            gap=(frame==0) ? 1024 : PERIOD;
            if(OFF && frame==OFF) gate=0;
            for(phase=0;phase<gap;phase=phase+1) begin
                ce=(phase==0);
                @(negedge clk);
            end
        end
        wait(&done);
        $display("PASS tb_pluck_registers: notes [%0d,%0d), isolated voice + production mixer captures",FIRST,LAST);
        $finish;
    end
endmodule
