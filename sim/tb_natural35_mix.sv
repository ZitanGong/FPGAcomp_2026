`timescale 1ns/1ps
module tb_natural35_mix;
reg clk=0,rst=1,valid=0;always #10 clk=~clk;
reg[559:0]samples=0;reg[2:0]volume=0;wire signed[15:0]out;wire done,clip;
reg ce=0;reg[34:0]gates=0,old_gate=0;reg[279:0]velocity=0;integer gain[0:34];
natural35_mix #(.VEL_EN(1)) dut(clk,rst,valid,samples,volume,out,done,clip,ce,gates,velocity);
integer i,f,vg,v;reg signed[63:0]sum,expected,p;reg signed[15:0]s;
initial begin for(i=0;i<35;i=i+1)gain[i]=128;repeat(4)@(negedge clk);rst=0;
for(f=0;f<256;f=f+1)begin
 volume=f%8;sum=0;
 gates=f%3==0?0:{35{1'b1}};
 for(i=0;i<35;i=i+1)begin
  s=f<8?32767:f<16?-32768:$random;samples[i*16+:16]=s;v=f<16?255:($random&255);velocity[i*8+:8]=v;
  if(gates[i]&&!old_gate[i])gain[i]=v>128?128:v;
  p=s*gain[i];p=(p+64-(p<0?1:0))>>>7;sum=sum+p;
 end
 old_gate=gates;ce=1;@(negedge clk);ce=0;repeat(2)@(negedge clk);
 case(volume)0:vg=0;1:vg=1;2:vg=2;3:vg=4;4:vg=8;5:vg=14;6:vg=18;7:vg=24;endcase
 expected=sum*3*vg;expected=(expected+256-(expected<0?1:0))>>>9;
 if(expected>32767)expected=32767;else if(expected< -32768)expected=-32768;
 valid=1;@(negedge clk);valid=0;velocity=0;wait(done);@(negedge clk);
 if(out!==expected[15:0])$fatal(1,"mix overflow/rounding case %0d got %0d want %0d",f,out,expected);
 @(negedge clk);
end
$display("PASS natural35 mix:256 vectors, all volumes, worst peaks, exact rounding, clamped velocity and held-gain latching");$finish;end
endmodule
