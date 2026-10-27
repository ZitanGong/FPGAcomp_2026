`timescale 1ns/1ps
module tb_detector_pipeline;
reg clk=0,rst=1,start=0;always #5 clk=~clk;
reg[863:0]delta=0,noise=0;reg[107:0]healthy=108'hffffffffff87fffffffffffffff;
wire[1:0]done;integer seed=20261026,trial,k,j,f,gid,ch,timeout,compares=0;
reg[31:0]desc;
genvar s;
generate for(s=0;s<2;s=s+1)begin: S
 wire[863:0]d=(s==1&&!start)?noise:delta;
 wire ba,bb,da,db;wire[1:0]ea,eb;wire[3:0]ca,cb;wire[1079:0]pa,pb;wire[19:0]xa,xb;
 touch_patch_detector #(.SNAPSHOT(s),.PRENORMALIZED(s==0),.OUTPUT_SNAPSHOT(s)) a(clk,rst,start,d,healthy,ba,da,ea,ca,pa,xa);
 touch_patch_detector_reference #(.SNAPSHOT(s),.PRENORMALIZED(s==0),.OUTPUT_SNAPSHOT(s)) b(clk,rst,start,d,healthy,bb,db,eb,cb,pb,xb);
 assign done[s]=da;
 always @(posedge clk)begin #1;
  if({ba,da,ea,ca,pa,xa}!=={bb,db,eb,cb,pb,xb})$fatal(1,"detector retiming changed output/cycle snapshot%0d case%0d newcycle%0d oldcycle%0d",s,trial,xa,xb);
  if(a.core_start && a.energy!==b.energy)$fatal(1,"energy not ready for core");
 end
end endgenerate
initial begin
 repeat(3)@(negedge clk);rst=0;
 for(trial=0;trial<64;trial=trial+1)begin
  delta=0;
  if(trial>0 && trial<56)begin
   for(f=0;f<1+trial%6;f=f+1)begin
    gid=$unsigned($random(seed))%209;desc=S[0].b.patch_desc(gid);
    for(j=0;j<4;j=j+1)if(j<desc[31:28])begin
     ch=(desc>>(j*7))&127;
     if(ch<108 && healthy[ch])delta[ch*8+:8]=trial%7==0?8'd7:trial%7==1?8'd11:trial%7==2?8'd12:12+$unsigned($random(seed))%244;
    end
   end
  end
  if(trial>=56)for(k=0;k<108;k=k+1)if(healthy[k])delta[k*8+:8]=trial%2?255:12;
  start=1;@(negedge clk);start=0;timeout=0;
  while(done!==2'b11)begin
   for(k=0;k<27;k=k+1)noise[k*32+:32]=$random(seed);
   @(negedge clk);timeout=timeout+1;compares=compares+2;
   if(timeout>260500)$fatal(1,"detector timeout");
  end
  repeat(3)@(negedge clk);
 end
 $display("PASS detector pipeline:%0d cycle comparisons,64 physical1..6-patch/threshold/dense/empty frames,SNAPSHOT0/1,all external outputs and energy at core start unchanged",compares);$finish;
end
endmodule
