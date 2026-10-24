`timescale 1ns/1ps
module tb_natural35_layout;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,update=0;reg[1:0]layout=1;reg[209:0]points=0;
 wire[209:0]mapped,screen;wire[79:0]gains;wire done,kdone;
 wire[34:0]keys;wire[279:0]kgain;
 natural35_layout_adapter dut(clk,rst,layout,update,points,{10{8'd128}},mapped,screen,gains,done);
 reg[1:0]last_layout=0;always @(posedge clk)last_layout<=layout;
 natural35_keymap km(clk,rst || last_layout!=layout,2'd1,done,mapped,gains,keys,kgain,kdone);
 integer l,r,c,rows,base,n,y,x,cycles,total=0;
 task commit;begin
  @(negedge clk);update=1;@(negedge clk);update=0;cycles=0;
  while(!kdone)begin @(negedge clk);cycles=cycles+1;if(cycles>130)$fatal(1,"layout latency exceeded");end
  if(keys!==(35'b1<<n))$fatal(1,"layout%0d physical row%0d col%0d expected%0d keys%h y%0d",l,r,c,n,keys,mapped[9:0]);
  if(screen[9:0]!==575-y)$fatal(1,"screen flip");
  if(gains[7:0]!==128)$fatal(1,"velocity changed");total=total+1;
 end endtask
 initial begin
  repeat(4)@(negedge clk);rst=0;repeat(150)@(negedge clk);
  for(l=1;l<=3;l=l+1)begin
   layout=l;points=0;repeat(150)@(negedge clk);
   rows=l==1?5:l==2?4:3;base=l==1?0:7;
   for(r=0;r<rows;r=r+1)for(c=0;c<7;c=c+1)begin
    // Raw row zero is the physical bottom/near edge; y increases away.
    y=((2*r+1)*576)/(2*rows);x=((2*c+1)*1024)/14;n=base+r*7+c;
    points[20:0]={1'b1,10'(x),10'(y)};commit();
   end
   // Endpoints remain in the nearest row, not an extra octave.
   y=0;x=0;r=0;c=0;n=base;points[20:0]={1'b1,10'd0,10'd0};commit();
   y=575;x=1023;r=rows-1;c=6;n=base+rows*7-1;points[20:0]={1'b1,10'd1023,10'd575};commit();
  end
  $display("PASS natural35 layouts: %0d cell/edge cases; physical lower-left=lowest, mirrored screen, velocity retained",total);$finish;
 end
 initial begin #1000000;$fatal(1,"timeout");end
endmodule
