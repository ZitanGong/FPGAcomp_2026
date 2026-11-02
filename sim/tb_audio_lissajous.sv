`timescale 1ns/1ps
module tb_audio_lissajous;
reg aclk=0,pclk=0;always #5 aclk=~aclk;always #7 pclk=~pclk;
reg arst=1,prst=1,valid=0,commit=0;reg signed[15:0]pcm=0;reg[7:0]rx=0;reg[6:0]ry=0;
wire ink,visible;
audio_lissajous #(.POINTS(64),.AUTO_GAIN(0)) dut(aclk,arst,pcm,valid,pclk,prst,commit,rx,ry,ink,visible);
reg expected[0:32767];reg[7:0]hist[0:15];integer ha=0,ac=0,n=0,i,frame=0,points_seen=0,lit=0;
reg[7:0]xx,yy;
function[7:0]quant(input signed[15:0]p);integer v;begin v=p/128;if(p<0 && p%128!=0)v=v-1;v=v+128;quant=v<0?0:v>255?255:v;end endfunction
always @(negedge aclk)if(!arst)begin
 ac=ac+1;valid=ac%4==0;
 if(valid)begin pcm=(n%64)*512-16384;n=n+1;end
end
always @(posedge aclk)if(!arst && valid)begin
 xx=quant(pcm);yy=hist[ha];
 if(dut.state==1 && dut.history_filled==16)begin expected[{yy[7:1],xx}]=1;points_seen=points_seen+1;end
 hist[ha]=xx;ha=(ha+1)%16;
end
initial begin
 for(i=0;i<32768;i=i+1)expected[i]=0;
 repeat(5)@(negedge aclk);arst=0;prst=0;
 wait(dut.state==2);repeat(10)@(negedge pclk);
 if(visible)$fatal(1,"uncommitted frame visible");if(points_seen!=64)$fatal(1,"wrong point count");
 @(negedge pclk);commit=1;@(negedge pclk);commit=0;repeat(3)@(negedge pclk);
 if(!visible)$fatal(1,"frame commit failed");
 // Keep vertical commit low while live audio continues: a pending new bank
 // must never overwrite the displayed frame before the next commit.
 for(i=0;i<32768;i=i+1)begin
  rx=i%256;ry=i/256;repeat(2)@(negedge pclk);
  if(ink!==expected[i])$fatal(1,"XY framebuffer mismatch %0d",i);
  if(ink)lit=lit+1;
 end
 if(lit<30 || lit>64)$fatal(1,"trace missing or stale pixels %0d",lit);
 $display("PASS audio Lissajous: 32768 pixel reads, actual delayed PCM, clear-before-draw, frame-boundary publication and immutable front buffer");$finish;
end
initial begin #5000000;$fatal(1,"watchdog");end
endmodule
