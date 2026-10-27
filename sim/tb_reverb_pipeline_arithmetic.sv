`timescale 1ns/1ps
module tb_pipeline_arithmetic;
reg clk=0,rst=1,ce=0,valid=0;always #5 clk=~clk;
reg[607:0]pcm=0;reg[2:0]volume=0;reg[37:0]gates=0;reg[303:0]velocity=0;
reg[127:0]target=0;reg[3:0]gate=0;wire[127:0]pa,pb;
integer seed=20261026,k,j,n,checks=0;
touch_glide ga(clk,rst,ce,gate,target,pa);touch_glide_reference gb(clk,rst,ce,gate,target,pb);
genvar v;
generate for(v=0;v<4;v=v+1)begin: M
 wire signed[15:0]a,b;wire da,db,ca,cb;
 natural38_mix #(.VEL_EN(v%2),.GAIN(v<2?3:1),.SHIFT(v<2?6:0)) ma(clk,rst,valid,pcm,volume,a,da,ca,ce,gates,velocity);
 natural38_mix_reference #(.VEL_EN(v%2),.GAIN(v<2?3:1),.SHIFT(v<2?6:0)) mb(clk,rst,valid,pcm,volume,b,db,cb,ce,gates,velocity);
 always @(posedge clk)begin #1;
  if({a,da,ca,ma.strike_product,ma.scaled_sample,ma.sum,ma.idx,ma.state}!=={b,db,cb,mb.strike_product,mb.scaled_sample,mb.sum,mb.idx,mb.state})$fatal(1,"mixer retiming changed sample/cycle cfg%0d cycle%0d",v,k);
 end
end endgenerate
initial begin
 for(k=0;k<200000;k=k+1)begin
  @(negedge clk);rst=(k==0 || $unsigned($random(seed))%1071==0);ce=$unsigned($random(seed))%7==0;valid=$unsigned($random(seed))%39==0;
  for(j=0;j<19;j=j+1)pcm[j*32+:32]=$random(seed);
  volume=$random(seed);gates={$random(seed),$random(seed)};
  for(j=0;j<9;j=j+1)velocity[j*32+:32]=$random(seed);velocity[303:288]=$random(seed);
  gate=$random(seed);for(j=0;j<4;j=j+1)target[j*32+:32]=$random(seed);
  if(k%8==0)target=0;if(k%8==1)target={128{1'b1}};
  if(k%8==2)target=pa+128'd63;if(k%8==3)target=pa-128'd63;
  if(k%8==4)target=pa+128'd64;if(k%8==5)target=pa-128'd64;
  @(posedge clk);#1;if(pa!==pb)$fatal(1,"glide weighted arithmetic changed frequency cycle%0d",k);
  checks=checks+5;
 end
 $display("PASS pipeline arithmetic:%0d cycle comparisons,4 mixer configurations,arbitrary changing operands/gates/CE/reset,full32 glide,unchanged done/clip/product",checks);$finish;
end
endmodule
