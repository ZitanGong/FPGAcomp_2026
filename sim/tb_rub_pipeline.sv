`timescale 1ns/1ps
module tb_rub_pipeline;
 reg clk=0,rst=1,ce=0,enable=1,update=0;
 always #5 clk=~clk;
 reg[9:0]gate=0;reg[209:0]points=0;reg[319:0]target=0;
 wire[319:0]base,reference_base;wire overrun,reference_overrun;
 organ_rub #(.VOICES(10),.MS_N(2),.QUIET_MS(4)) dut(clk,rst,ce,enable,update,gate,points,target,base,overrun);
 organ_rub_before_context #(.VOICES(10),.MS_N(2),.QUIET_MS(4)) reference(clk,rst,ce,enable,update,gate,points,target,reference_base,reference_overrun);
 integer tick=0,n,v,x,y,checks=0;
 always @(negedge clk)begin
  tick=tick+1;ce=(tick%31)==0;
  if(!rst)begin
   if(base!==reference_base || overrun!==reference_overrun)$fatal(1,"gesture context pipeline changed behavior tick=%0d",tick);
   checks=checks+1;
  end
 end
 initial begin
  repeat(4)@(posedge clk);#1;rst=0;
  for(n=0;n<2000;n=n+1)begin
   wait(dut.state==0);@(posedge clk);#1;
   if(n%17==0)gate=10'h3ff^(10'b1<<(n%10));else gate=10'h3ff;
   if(n%200<150)for(v=0;v<10;v=v+1)begin
    x=(n*19+v*73)%1024;y=(n*7+v*41)%576;
    points[v*21+:21]={1'b1,10'(x),10'(y)};
    target[v*32+:32]=10000000+x*3000;
   end
   update=1;@(posedge clk);#1;update=0;
   wait(dut.state==0);
   if(n%100==99)begin enable=0;repeat(3)@(posedge clk);#1;enable=1;end
  end
  if(overrun || checks<140000)$fatal(1,"insufficient gesture coverage");
  $display("PASS gesture context pipeline: %0d exact ten-voice cycle comparisons, movement, quiet holds, release/reuse and bypass",checks);$finish;
 end
 initial begin #3000000;$fatal(1,"gesture timeout");end
endmodule
