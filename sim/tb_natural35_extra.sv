`timescale 1ns/1ps
module tb_natural35_extra;
reg clk=0,rst=1,ce=0;always #5 clk=~clk;
reg[2:0]keys=0;reg[1:0]timbre=0;
wire[47:0]samples;wire valid,clip;
natural35_extra_synth #(.FCW_WRITABLE(0),.PIANO_FIXED_FCW(1),.WAVE_COMPACT(1)) dut(
 .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(3'd2),.pitch_bend(16'd0),
 .cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),.a_n(16'd51),.d_n(16'd2563),.s_lv(16'd32768),.r_n(16'd5127),
 .samples(samples),.sample_valid(valid),.clip(clip),.key_vel({3{8'd128}}));
integer t,f,k,count;reg[2:0]audible;
always @(negedge clk)if(!rst && valid)begin
 count=count+1;
 if(^samples===1'bx || clip)$fatal(1,"extra voice unknown or divider overrun");
 for(k=0;k<3;k=k+1)if($signed(samples[k*16+:16])!=0)audible[k]=1;
end
initial begin
 for(t=0;t<4;t=t+1)begin
  rst=1;ce=0;keys=0;timbre=t;repeat(8)@(negedge clk);
  rst=0;keys=7;count=0;audible=0;
  for(f=0;f<600;f=f+1)begin ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);end
  if(count!=600 || audible!=7)$fatal(1,"extra timbre%0d count%0d audible%h",t,count,audible);
 end
 $display("PASS natural35 extra: B1/F#3/F#4, all four timbres,2400 frames, no divider overrun");$finish;
end
endmodule
