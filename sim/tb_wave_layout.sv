`timescale 1ns/1ps
module tb_wave_layout;
reg clk=0,rst=1,ac=0;always #6.667 clk=~clk;always #9.5 ac=~ac;
reg[13:0]x=0,y=0;reg[1:0]layout=1;reg[34:0]keys=0;
wire[23:0]kc,wc;wire kr,wr;
natural35_grid_hdmi #(.COMPACT(1)) keys_view(clk,rst,x,y,layout,keys,kc,kr);
pcm_wave_hdmi wave(ac,rst,16'sd0,1'b0,clk,rst,1'b0,x,y,wc,wr);
integer l,r,c,n,rows,total=0,i;
task point(input integer xx,yy);begin x=xx;y=yy;repeat(10)@(negedge clk);end endtask
initial begin
 repeat(6)@(negedge clk);rst=0;
 for(l=1;l<=3;l=l+1)begin
  layout=l;rows=l==1?5:l==2?4:3;
  for(r=0;r<rows;r=r+1)for(c=0;c<7;c=c+1)begin
   n=((l==3?3:4)-r)*7+c;keys=35'd1<<n;
   point(660+c*80+40,36+(2*r+1)*140/(2*rows));
   if(!kr||wr||kc!==24'hffb74d)$fatal(1,"compact key %0d %0d %0d",l,r,c);
   keys=0;repeat(10)@(negedge clk);
   if(kc!==24'hb8d2de)$fatal(1,"key highlight stuck");total=total+1;
  end
 end
 for(i=0;i<512;i=i+1)begin
  point(684+i,288);if(!wr||kr||wc!==24'h58ffce)$fatal(1,"silence line %0d",i);
 end
 point(684,289);if(wc===24'h58ffce)$fatal(1,"wrong vertical alignment");
 point(660,212);if(!wr||wc!==24'h365369)$fatal(1,"border");
 point(639,288);if(wr||kr)$fatal(1,"overlap heatmap");
 point(940,380);if(wr||kr)$fatal(1,"overlap bar panel");
 $display("PASS waveform layout: %0d compact cells, 512-pixel zero line, bounds/alignment",total);$finish;
end
endmodule
