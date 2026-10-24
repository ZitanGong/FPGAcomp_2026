`timescale 1ns/1ps
module tb_natural35_divbank;
reg clk=0,rst=1,ce=0;always #10 clk=~clk;
reg[34:0]request=0;reg[559:0]nums=0,dens=0;wire[559:0]qs,rs;wire overrun;
natural35_divbank dut(clk,rst,request,nums,dens,qs,rs,overrun,ce);
integer i,f;reg[15:0]a,b;
initial begin
 repeat(4)@(negedge clk);rst=0;
 for(f=0;f<64;f=f+1)begin
  for(i=0;i<35;i=i+1)begin nums[i*16+:16]=$random;dens[i*16+:16]=$random;end
  if(f==0)begin nums={35{16'hffff}};dens={35{16'd0}};end
  ce=1;@(negedge clk);ce=0;request={35{1'b1}};@(negedge clk);request=0;
  repeat(800)@(negedge clk);
  for(i=0;i<35;i=i+1)begin a=nums[i*16+:16];b=dens[i*16+:16];if(b==0)b=1;
   if(qs[i*16+:16]!==a/b || rs[i*16+:16]!==a%b)$fatal(1,"division %0d/%0d",a,b);end
  if(overrun || dut.pending || dut.state!=0)$fatal(1,"deadline missed");
  repeat(222)@(negedge clk);
 end
 $display("PASS natural35 divider: 2240 exact divisions; simultaneous35 complete before800/1024 clocks");$finish;
end
endmodule
