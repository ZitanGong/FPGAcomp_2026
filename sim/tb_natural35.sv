`timescale 1ns/1ps
module tb_natural35;
GSR GSR(.GSRI(1'b1));
reg clk=0,rst=1,ce=0;always #10 clk=~clk;
reg[34:0]keys=0;reg[1:0]timbre=0;
wire signed[15:0]pcm;wire valid,clip;
natural35_synth #(.VEL_EN(1),.WAVE_COMPACT(1),.FCW_WRITABLE(0),.PIANO_FIXED_FCW(1),.GAIN(3),.SHIFT(6)) dut(
 .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(3'd2),
 .pitch_bend(16'sd0),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
 .a_n(16'd51),.d_n(16'd2563),.s_lv(16'd32768),.r_n(16'd5127),
 .pcm(pcm),.valid(valid),.clip(clip),.key_vel({35{8'd128}}));
integer t,f,k,seen=0,nonzero=0;reg[34:0]audible;
always @(posedge clk)if(!rst && valid)begin
 if(^pcm===1'bx)$fatal(1,"unknown PCM");
 if(clip)$fatal(1,"unexpected low-volume clipping");
 seen=seen+1;if(pcm!=0)nonzero=nonzero+1;
end
initial begin
 for(t=0;t<4;t=t+1)begin
  @(negedge clk);rst=1;ce=0;keys=0;timbre=t;
  repeat(8)@(negedge clk);rst=0;keys={35{1'b1}};seen=0;nonzero=0;audible=0;
  for(f=0;f<400;f=f+1)begin
   ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);
   for(k=0;k<35;k=k+1)if($signed(dut.voices[k*16+:16])!=0)audible[k]=1;
  end
  if(seen!=400 || nonzero<10 || audible!={35{1'b1}})$fatal(1,"timbre %0d frames %0d nonzero %0d voices %h",t,seen,nonzero,audible);
  $display("PASS natural35 timbre=%0d frames=%0d audible=%h",t,seen,audible);
 end
 $finish;
end
endmodule
