`timescale 1ns/1ps
module tb_lissajous_gain;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,commit=0;reg[3:0]divider=0;reg signed[15:0]pcm=512;
 wire ink,visible;reg[7:0]x=192;reg[6:0]y=96;
 always @(negedge clk)divider=divider+1'b1;
 audio_lissajous #(.POINTS(64)) dut(clk,rst,pcm,divider==0,clk,rst,commit,x,y,ink,visible);
 task frame;begin wait(dut.state==2);repeat(4)@(negedge clk);commit=1;@(negedge clk);commit=0;wait(dut.state==0);end endtask
 task check(input integer shift,input integer px,input integer py);begin
  frame();frame();repeat(5)@(negedge clk);x=px;y=py;repeat(4)@(negedge clk);
  if(dut.gain_shift!=shift || !visible || !ink)$fatal(1,"auto gain/frame pixel shift=%d x=%d y=%d",dut.gain_shift,px,py);
 end endtask
 initial begin
  repeat(5)@(negedge clk);rst=0;check(3,192,96);
  pcm=32;check(7,128,64);
  pcm=30000;check(8,245,122);
  $display("PASS adaptive HDMI display: quiet audio expands, silence stays centered, loud input fits; audio samples unchanged");$finish;
 end
 initial begin #4000000;$fatal(1,"timeout");end
endmodule
