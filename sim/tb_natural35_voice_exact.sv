`timescale 1ns/1ps
module tb_natural35_voice_exact;
reg clk=0,rst=1,ce=0,gate=0;always #10 clk=~clk;
reg[1:0]timbre=0;reg signed[15:0]piano=0;wire signed[15:0]a,b;wire va,vb;
wire req;wire[15:0]num,den;wire[559:0]qs,rs;wire overrun;
natural35_divbank bank(clk,rst,{34'd0,req},{544'd0,num},{544'd0,den},qs,rs,overrun,ce);
natural35_voice #(.WAVE_COMPACT(1),.NOTE_GAIN(18022),.KS_DELAY(195),.KS_NOTE_GAIN(20812)) actual(
 .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),.pitch_bend(16'sd0),.fcw(32'h014e6d33),.piano_in(piano),
 .a_n(16'd51),.d_n(16'd2563),.s_lv(16'd32768),.r_n(16'd5127),.pcm(a),.valid(va),
 .div_request(req),.div_num(num),.div_den(den),.div_quo(qs[15:0]),.div_rem(rs[15:0]));
voice #(.WAVE_COMPACT(1),.NOTE_GAIN(18022),.KS_DELAY(195),.KS_NOTE_GAIN(20812)) expected(
 .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),.pitch_bend(16'sd0),.fcw(32'h014e6d33),.piano_in(piano),
 .a_n(16'd51),.d_n(16'd2563),.s_lv(16'd32768),.r_n(16'd5127),.pcm(b),.valid(vb));
integer f;always @(negedge clk)if(!rst && (a!==b || va!==vb))$fatal(1,"voice mismatch frame%0d timbre%0d got%0d want%0d",f,timbre,a,b);
initial begin repeat(5)@(negedge clk);rst=0;
for(f=0;f<4000;f=f+1)begin
 timbre=f/1000;gate=f%1000<500 || (f%1000>=550 && f%1000<600);piano=$random;
 ce=1;@(negedge clk);ce=0;repeat(127)@(negedge clk);
 if(overrun)$fatal(1,"divider deadline");
end
$display("PASS natural35 voice simplification:4000 PCM samples across all four timbres identical every clock to original voice");$finish;end
endmodule
