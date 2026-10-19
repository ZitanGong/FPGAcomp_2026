`timescale 1ns/1ps
// Exhaust the amplitude expression itself, independent of audio excitation.
module amp_fold_pair #(parameter NG=32768,KG=32768)(
    input [15:0] env, input [1:0] timbre, output bad
);
    voice #(.NOTE_GAIN(NG),.KS_NOTE_GAIN(KG)) dut(
        .clk(1'b0),.rst(1'b1),.ce(1'b0),.gate(1'b0),.timbre(timbre),
        .pitch_bend(16'sd0),.fcw(32'd0),.piano_in(16'sd0),
        .a_n(16'd0),.d_n(16'd0),.s_lv(16'd0),.r_n(16'd0),.pcm(),.valid());
    voice_v9 #(.NOTE_GAIN(NG),.KS_NOTE_GAIN(KG)) ref_v9(
        .clk(1'b0),.rst(1'b1),.ce(1'b0),.gate(1'b0),.timbre(timbre),
        .pitch_bend(16'sd0),.fcw(32'd0),.piano_in(16'sd0),
        .a_n(16'd0),.d_n(16'd0),.s_lv(16'd0),.r_n(16'd0),.pcm(),.valid());
    initial begin
        force dut.adsr_env=env;
        force ref_v9.adsr_env=env;
    end
    assign bad=(dut.tracked_amp !== ref_v9.tracked_amp);
endmodule

module tb_amp_fold_exhaustive;
    `include "gain_fold_functions.vh"
    reg [15:0] env=0;
    reg [1:0] timbre=0;
    wire [25:0] bad;
    genvar g;
    generate for(g=0;g<21;g=g+1) begin: NOTE
        amp_fold_pair #(.NG(note_gain(g)),.KG(ks_note_gain(g))) test(env,timbre,bad[g]);
    end endgenerate
    // Preserve the original slicing even for gains outside the production
    // attenuation-only range. These are arithmetic boundary probes only.
    amp_fold_pair #(.NG(0),.KG(65535)) b0(env,timbre,bad[21]);
    amp_fold_pair #(.NG(65535),.KG(0)) b1(env,timbre,bad[22]);
    amp_fold_pair #(.NG(65535),.KG(65535)) b2(env,timbre,bad[23]);
    amp_fold_pair #(.NG(32769),.KG(32769)) b3(env,timbre,bad[24]);
    amp_fold_pair #(.NG(1),.KG(1)) b4(env,timbre,bad[25]);
    integer e,t;
    initial begin
        for(e=0;e<65536;e=e+1) begin
            env=e;
            for(t=0;t<4;t=t+1) begin
                timbre=t;#1;
                if(|bad) $fatal(1,"amplitude mismatch env=%0d timbre=%0d mask=%h",e,t,bad);
            end
        end
        $display("PASS tb_amp_fold_exhaustive: 6815744 exact 33-bit comparisons, all envelopes/four timbres/26 gain pairs");
        $finish;
    end
endmodule
