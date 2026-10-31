`timescale 1ns/1ps
module tb_video_timing_pipeline;
 reg clk=0,rst=1;always #5 clk=~clk;
 wire[30:0]before_stage,after_stage;reg[30:0]expected;integer n,pixels=0;
 video_timing_ctrl a(.pixel_clock(clk),.reset(rst),.ext_sync(1'b0),.pixel_x(before_stage[30:17]),.pixel_y(before_stage[16:3]),.video_vsync(before_stage[2]),.video_hsync(before_stage[1]),.video_den(before_stage[0]));
 video_timing_ctrl #(.OUTPUT_PIPELINE(1)) b(.pixel_clock(clk),.reset(rst),.ext_sync(1'b0),.pixel_x(after_stage[30:17]),.pixel_y(after_stage[16:3]),.video_vsync(after_stage[2]),.video_hsync(after_stage[1]),.video_den(after_stage[0]));
 always @(posedge clk)expected<=rst?0:before_stage;
 initial begin
  repeat(3)@(negedge clk);rst=0;
  for(n=0;n<1650*750*2;n=n+1)begin
   @(negedge clk);
   if(after_stage!==expected)$fatal(1,"coordinate/sync pipeline misalignment at cycle %0d",n);
   if(after_stage[0])pixels=pixels+1;
  end
  if(pixels!=1280*720*2)$fatal(1,"visible pixel count changed %0d",pixels);
  $display("PASS video timing: two complete 720p rasters, exact one-cycle coordinate/HS/VS/DE alignment, unchanged frame and line lengths");$finish;
 end
endmodule
