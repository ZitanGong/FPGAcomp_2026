`timescale 1ns/1ps
module tb_matrix_hdmi;
 reg clk=0,rst=1;always #5 clk=~clk;
 reg[13:0]x=0,y=0;reg[1:0]layout=0;reg[34:0]keys=0;
 wire[23:0]color;wire region;integer mode,r,c,n,cols,rows,cw,ch,checks=0;
 matrix_grid_hdmi dut(clk,rst,x,y,layout,keys,color,region);
 initial begin
 repeat(4)@(negedge clk);rst=0;
 for(mode=1;mode<=2;mode=mode+1)begin
  layout=mode;cols=mode==1?7:8;rows=mode==1?5:4;cw=560/cols;ch=280/rows;
  for(r=0;r<rows;r=r+1)for(c=0;c<cols;c=c+1)begin
   n=r*cols+c;keys=35'd1<<n;x=660+c*cw+cw/2;y=64+r*ch+ch/2;
   repeat(9)@(negedge clk);
   if(!region || color!==24'hffb74d)$fatal(1,"HDMI cell mismatch mode=%0d row=%0d col=%0d color=%h",mode,r,c,color);
   checks=checks+1;
  end
 end
 layout=0;repeat(9)@(negedge clk);if(region)$fatal(1,"HDMI matrix hides legacy display");
 $display("PASS matrix HDMI: %0d cell centers, 35/32 layouts, actual-note highlights and legacy transparency",checks);$finish;
 end
endmodule
