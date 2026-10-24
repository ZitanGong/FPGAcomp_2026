`timescale 1ns/1ps
module tb_natural35_adsr;
reg clk=0,rst=1,ce=0;always #10 clk=~clk;
reg[34:0]gates=0;reg[15:0]an=51,dn=25,sl=32768,rn=51;
wire[34:0]requests;wire[559:0]nums,dens,qs,rs,a,b;wire[104:0]sa,sb;wire overrun;
natural35_divbank bank(clk,rst,requests,nums,dens,qs,rs,overrun,ce);
genvar n;generate for(n=0;n<35;n=n+1)begin
natural35_adsr actual(clk,rst,ce,gates[n],an,dn,sl,rn,a[n*16+:16],sa[n*3+:3],requests[n],nums[n*16+:16],dens[n*16+:16],qs[n*16+:16],rs[n*16+:16]);
adsr expected(clk,rst,ce,gates[n],an,dn,sl,rn,b[n*16+:16],sb[n*3+:3]);end endgenerate
integer f;
initial begin repeat(4)@(negedge clk);rst=0;
for(f=0;f<1000;f=f+1)begin
 if(f%97==0)gates={35{1'b1}};else if(f%97==55)gates=0;else if(f%11==0)gates={$random,$random};
 if(f==300)begin an=1;dn=0;rn=1;end
 if(f==600)begin an=0;dn=2;rn=0;end
 ce=1;@(negedge clk);ce=0;
 if(a!==b || sa!==sb || overrun)$fatal(1,"ADSR mismatch frame %0d",f);
 repeat(1023)@(negedge clk);
end
$display("PASS natural35 ADSR: 35000 per-voice envelope/state samples match independent dividers, no frame overrun");$finish;end
endmodule
