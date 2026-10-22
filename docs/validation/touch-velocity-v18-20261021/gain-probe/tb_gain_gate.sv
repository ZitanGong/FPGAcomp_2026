`timescale 1ns/1ps
module tb_gain_gate;
GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,ce=0,valid=0;always #10 clk=~clk;
reg [20:0] gate=0;reg [167:0] velocity=0;reg [335:0] pcm=0;wire [335:0] out,ref_out;wire done,ref_done;
velocity_gain_probe dut(.clk(clk),.rst(rst),.ce(ce),.valid(valid),.gate(gate),.velocity(velocity),.pcm(pcm),.out(out),.done(done));
reference_strike_gain ref_dut(.clk(clk),.rst(rst),.ce(ce),.valid(valid),.gate(gate),.velocity(velocity),.pcm(pcm),.out(ref_out),.done(ref_done));
integer t,k,seed=41021,checks=0;
initial begin
 repeat(4)@(negedge clk);rst=0;
 for(t=0;t<1024;t=t+1)begin
  @(negedge clk);rst=t==400;ce=t%4==0;valid=t%3!=0;
  if(ce)gate=$random(seed);
  for(k=0;k<21;k=k+1)begin velocity[k*8 +: 8]=$random(seed);pcm[k*16 +: 16]=$random(seed);end
  if(t%16==0)begin pcm[15:0]=16'h8000;pcm[31:16]=16'h7fff;end
  @(posedge clk);#2;
  if(done!==ref_done || out!==ref_out)$fatal(1,"actual gain netlist mismatch cycle=%0d got=%h expected=%h",t,out,ref_out);
  checks=checks+21;
 end
 $display("PASS actual synthesized dynamic gain: %0d signed sample comparisons; 21 voices, arbitrary velocity, clamp, hold, CE, valid and reset",checks);$finish;
end endmodule
