`timescale 1ns/1ps
module coord_width_pair #(
 parameter PIPE=1, HL=1650, VL=750, HS=40, HB=220, HV=1280,
 parameter VS=5, VB=20, VV=720, SH=1079, SV=132
)(input clk,reset,ext_sync,done);
 wire [59:0] expected,actual;
 video_timing_ctrl_46_before_width #(.OUTPUT_PIPELINE(PIPE),
  .video_hlength(HL),.video_vlength(VL),.video_hsync_len(HS),.video_hbp_len(HB),.video_h_visible(HV),
  .video_vsync_len(VS),.video_vbp_len(VB),.video_v_visible(VV),.sync_h_pos(SH),.sync_v_pos(SV)) reference(
  .pixel_clock(clk),.reset(reset),.ext_sync(ext_sync),.timing_h_pos(expected[59:46]),.timing_v_pos(expected[45:32]),
  .pixel_x(expected[31:18]),.pixel_y(expected[17:4]),.video_vsync(expected[3]),.video_hsync(expected[2]),
  .video_den(expected[1]),.video_line_start(expected[0]));
 video_timing_ctrl #(.OUTPUT_PIPELINE(PIPE),
  .video_hlength(HL),.video_vlength(VL),.video_hsync_len(HS),.video_hbp_len(HB),.video_h_visible(HV),
  .video_vsync_len(VS),.video_vbp_len(VB),.video_v_visible(VV),.sync_h_pos(SH),.sync_v_pos(SV)) candidate(
  .pixel_clock(clk),.reset(reset),.ext_sync(ext_sync),.timing_h_pos(actual[59:46]),.timing_v_pos(actual[45:32]),
  .pixel_x(actual[31:18]),.pixel_y(actual[17:4]),.video_vsync(actual[3]),.video_hsync(actual[2]),
  .video_den(actual[1]),.video_line_start(actual[0]));
 integer checks=0,visible=0,max_x=0,max_y=0;
 always @(posedge clk) begin
  #1;
  if(actual !== expected) $fatal(1,"coordinate equivalence %0dx%0d pipe=%0d actual=%h expected=%h",HV,VV,PIPE,actual,expected);
  checks=checks+1;
  if(actual[1]) begin
   visible=visible+1;
   if(actual[31:18]>=HV || actual[17:4]>=VV) $fatal(1,"coordinate outside visible area");
   if(actual[31:18]>max_x)max_x=actual[31:18];
   if(actual[17:4]>max_y)max_y=actual[17:4];
  end
 end
 always @(posedge done) begin
  if(checks<3600000 || visible<HV*VV || max_x!=HV-1 || max_y!=VV-1)
   $fatal(1,"insufficient raster coverage %0dx%0d pipe=%0d checks=%0d visible=%0d max=%0d,%0d",HV,VV,PIPE,checks,visible,max_x,max_y);
  $display("PASS coordinates %0dx%0d pipe=%0d cycles=%0d visible=%0d max=%0d,%0d",HV,VV,PIPE,checks,visible,max_x,max_y);
 end
endmodule

module tb_video_coord_width;
 reg clk=0,reset=1,ext_sync=0,done=0;
 always #5 clk=~clk;
 coord_width_pair #(.PIPE(0)) p720_comb(clk,reset,ext_sync,done);
 coord_width_pair #(.PIPE(1)) p720_pipe(clk,reset,ext_sync,done);
 coord_width_pair #(.HL(2200),.VL(1125),.HS(44),.HB(148),.HV(1920),.VS(5),.VB(36),.VV(1080)) p1080_pipe(clk,reset,ext_sync,done);
 coord_width_pair #(.PIPE(0),.HL(47),.VL(19),.HS(3),.HB(5),.HV(23),.VS(2),.VB(3),.VV(11),.SH(7),.SV(3)) odd_comb(clk,reset,ext_sync,done);
 coord_width_pair #(.PIPE(1),.HL(47),.VL(19),.HS(3),.HB(5),.HV(23),.VS(2),.VB(3),.VV(11),.SH(7),.SV(3)) odd_pipe(clk,reset,ext_sync,done);
 coord_width_pair #(.HL(7),.VL(5),.HS(1),.HB(1),.HV(1),.VS(1),.VB(1),.VV(1),.SH(3),.SV(3)) single_pixel(clk,reset,ext_sync,done);
 integer tick;
 initial begin
  for(tick=0;tick<3600010;tick=tick+1)begin
   @(negedge clk);
   reset=(tick<4 || (tick>=1000 && tick<1004));
   ext_sync=(tick==400000 || tick==700000);
  end
  done=1;#2;
  $display("PASS video coordinate width: 21600060 cycle comparisons, reset and external sync, 720p/1080p/odd/single-pixel");
  $finish;
 end
endmodule
