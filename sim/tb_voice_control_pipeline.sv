`timescale 1ns/1ps
module tb_voice_control_pipeline;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=1,ce=0,gate=0;always #5 clk=~clk;
 reg[1:0]timbre=2;reg[31:0]fcw=21946791;reg[43:0]params=0;
 wire[31:0]pcm;wire[1:0]valid;integer samples=0,heard=0,n,t;
 genvar g;generate for(g=0;g<2;g=g+1)begin: V
  natural35_voice #(.CONTROL_PIPELINE(g),.EXPRESSION_GAIN(1),.EXTERNAL_BEND(1),.KS_DELAY(391)) voice(
   .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),.fcw(fcw),.pitch_bend(16'sd0),.physical_adsr(1'b0),
   .piano_in(16'sd1234),.a_n(16'd1),.d_n(16'd1),.s_lv(16'd32768),.r_n(16'd1),
   .pcm(pcm[g*16+:16]),.valid(valid[g]),.div_quo(16'd1),.div_rem(16'd0),.wave_in(16'sd0),
   .expression_active(1'b1),.expression_gain(16'd32768),.pluck_params(params));
 end endgenerate
 always @(negedge clk)if(!rst)begin
  if(valid[0]!==valid[1])$fatal(1,"PCM schedule changed");
  if(valid[0])begin
   samples=samples+1;if(pcm[15:0]!=0)heard=heard+1;
   if(pcm[15:0]!==pcm[31:16])$fatal(1,"pipeline PCM differs sample %0d: %h",samples,pcm);
  end
 end
 task frame;begin ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);end endtask
 initial begin
  params={10'd391,13'd2048,5'd7,16'd16423};repeat(5)@(negedge clk);rst=0;
  // All changes are immediately before CE, including legato retriggers.
  for(t=0;t<3;t=t+1)begin
   fcw=fcw+2000;params={10'(391+t*13),13'(t==0?2048:t==1?537:4060),5'd7,16'd16423};
   gate=1;repeat(64)frame();
   fcw=fcw+1000;params={10'd348,13'(t==0?4060:t==1?2048:537),5'd7,16'd17084};repeat(64)frame();
   gate=0;repeat(40)frame();
   timbre=3;gate=1;repeat(8)frame();timbre=2;
  end
  if(heard<300)$fatal(1,"insufficient sound");
  $display("PASS voice control pipeline: %0d exact PCM samples, unchanged valid, CE-edge attacks, semitone retriggers, release and timbre switches",samples);$finish;
 end
 initial begin #10000000;$fatal(1,"voice timeout");end
endmodule
