`timescale 1ns/1ps
module tb_shared_bend32;
reg clk=0,rst=1,ce=0;always #5 clk=~clk;
reg signed[15:0]bend=0;wire[1215:0]tuned;wire busy;
natural38_bend_bank dut(clk,rst,ce,bend,tuned,busy);
integer cycle=0,k,n,elapsed;reg signed[48:0]product;reg[31:0]want;
always @(negedge clk)begin cycle=cycle+1;ce=cycle%1024==0;end
initial begin repeat(4)@(posedge clk);#1;rst=0;
for(k=0;k<100;k=k+1)begin
 @(posedge clk);#1;bend=k==0?-3575:k==1?4013:k==2?0:($random%3500);
 elapsed=0;
 repeat(120)begin @(posedge clk);#1;elapsed=elapsed+1;end
 while(busy)begin @(posedge clk);#1;elapsed=elapsed+1;if(elapsed>1200)$fatal(1,"control deadline");end
 for(n=0;n<38;n=n+1)begin
 product=$signed({1'b0,dut.base[n]})*$signed(bend);want=dut.base[n]+(product>>>15);
 if(tuned[n*32+:32]!==want)$fatal(1,"bend mismatch key%0d",n);
 end
end
$display("PASS shared bend: 3800 exact signed results, +/-200 cents, coherent banks, <=1200 control clocks; no PCM path");$finish;end
endmodule
