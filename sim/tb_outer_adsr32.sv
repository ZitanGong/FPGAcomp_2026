`timescale 1ns/1ps
module tb_outer_adsr32;
reg clk=0,rst=1,ce=0,gate=0,outer=0;always #5 clk=~clk;
reg[1:0]t=0;reg[15:0]a=4,d=4,s=32768,r=4;
wire signed[15:0]x,y;wire vx,vy;wire req;wire[15:0]num,den,quo,rem;
div16 dv(clk,rst,req,num,den,quo,rem,,);
natural35_voice #(.OUTER_ADSR(1),.EXTERNAL_BEND(1),.KS_DELAY(64),.NOTE_GAIN(32768),.KS_NOTE_GAIN(32768)) dut(
.clk(clk),.rst(rst),.ce(ce),.gate(gate),.physical_adsr(outer),.timbre(t),.pitch_bend(16'd0),.fcw(32'd21917424),.piano_in(16'sd10000),
.a_n(a),.d_n(d),.s_lv(s),.r_n(r),.pcm(x),.valid(vx),.div_request(req),.div_num(num),.div_den(den),.div_quo(quo),.div_rem(rem));
reference_voice #(.KS_DELAY(64),.NOTE_GAIN(32768),.KS_NOTE_GAIN(32768)) refv(
.clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(t),.pitch_bend(16'd0),.fcw(32'd21917424),.piano_in(16'sd10000),
.a_n(a),.d_n(d),.s_lv(s),.r_n(r),.pcm(y),.valid(vy),.div_quo(quo),.div_rem(rem));
integer f,i;integer checks=0;
task frame;begin ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);end endtask
initial begin repeat(5)@(negedge clk);rst=0;repeat(5)@(negedge clk);
for(i=0;i<4;i=i+1)begin t=i;
for(f=0;f<140;f=f+1)begin gate=f%60<40;frame();if(x!==y||vx!==vy)$fatal(1,"bypass mismatch %0d %0d %0d %0d",i,f,x,y);checks=checks+1;end end
// No source stretching: outer S=0 must mute a held physical source.
for(i=2;i<4;i=i+1)begin
t=i;gate=0;outer=1;a=4;d=4;s=0;r=0;repeat(10)frame();gate=1;repeat(14)frame();
if(x!==0||dut.adsr_env!==0)$fatal(1,"physical sustain-zero failed");
gate=0;repeat(3)frame();
end
// Piano constant test source makes envelope shape measurable independently.
t=3;a=4;d=4;s=32768;r=4;gate=1;repeat(12)frame();
if(x<4997||x>5002)$fatal(1,"piano sustain gain %0d",x);
gate=0;repeat(7)frame();if(x!==0)$fatal(1,"piano release");
$display("PASS outer ADSR: 560 bypass samples exactly match v31, physical sustain mute, piano sustain/release; unchanged valid timing");$finish;
end
endmodule
