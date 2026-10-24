`timescale 1ns/1ps
module tb_natural35_hdmi;
reg clk=0,rst=1;always #5 clk=~clk;
reg[13:0]x=0,y=0;reg[34:0]keys=0;wire[23:0]color;wire region;
reg[1:0]layout=1;
natural35_grid_hdmi dut(clk,rst,x,y,layout,keys,color,region);
integer r,c,n,l,rows,total=0;
initial begin repeat(4)@(negedge clk);rst=0;
for(l=1;l<=3;l=l+1)begin
layout=l;rows=l==1?5:l==2?4:3;
for(r=0;r<rows;r=r+1)for(c=0;c<7;c=c+1)begin
 x=660+c*80+40;y=64+(2*r+1)*280/(2*rows);n=((l==3?3:4)-r)*7+c;keys=35'd1<<n;
 repeat(12)@(negedge clk);
 if(!region || color!==24'hffb74d)$fatal(1,"HDMI key mismatch row%0d col%0d",r,c);
 keys=0;repeat(12)@(negedge clk);
 if(color!==24'hb8d2de)$fatal(1,"natural key should be white");
 total=total+1;
end
end
$display("PASS natural35 HDMI: %0d cells across 3/4/5-row layouts; lower-left is lowest",total);$finish;end
endmodule
