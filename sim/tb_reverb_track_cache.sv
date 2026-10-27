`timescale 1ns/1ps
module tb_tracks_cache;
reg clk=0,rst=1,start=0;always #5 clk=~clk;
reg[3:0]count=0;reg[863:0]delta=0,noise_delta=0;reg[1079:0]patches=0,noise_patches=0;
wire[2:0]done;reg[2:0]finished=0;
integer seed=20261027,trial,k,j,f,gid,ch,timeout,checks=0;reg[31:0]desc;
always @(posedge clk)if(rst||start)finished<=0;else finished<=finished|done;
genvar s;
generate for(s=0;s<3;s=s+1)begin: S
 localparam SNAP=s!=0,PIPE=s!=2,VEL=s!=2;
 wire[863:0]d=SNAP&&!start?noise_delta:delta;
 wire[1079:0]p=SNAP&&!start?noise_patches:patches;
 wire ba,bb,da,db,ea,eb;wire[209:0]pa,pb,oa,ob;wire[159:0]sa,sb;
 wire[20:0]na,nb,ona,onb,offa,offb;wire[19:0]ca,cb;wire[167:0]va,vb;wire[79:0]ta,tb;
 touch_patch_tracks #(.SNAPSHOT(SNAP),.PIPELINED(PIPE),.VELOCITY_EN(VEL)) a(clk,rst,start,count,d,p,ba,da,ea,pa,sa,oa,na,ona,offa,ca,va,ta);
 touch_patch_tracks_reference #(.SNAPSHOT(SNAP),.PIPELINED(PIPE),.VELOCITY_EN(VEL)) b(clk,rst,start,count,d,p,bb,db,eb,pb,sb,ob,nb,onb,offb,cb,vb,tb);
 assign done[s]=da;
 integer q;
 always @(posedge clk)begin #1;
  if({ba,da,ea,pa,sa,oa,na,ona,offa,ca,va,ta}!=={bb,db,eb,pb,sb,ob,nb,onb,offb,cb,vb,tb})$fatal(1,"track cache changed result/cycle config%0d frame%0d cycle%0d",s,trial,ca);
  if(a.state==2 || a.state==4)for(q=0;q<10;q=q+1)if(a.cell_owners_q[q]!==b.patch_mask[q][b.ch])$fatal(1,"ownership cache not ready");
 end
end endgenerate
initial begin
 repeat(3)@(negedge clk);rst=0;
 for(trial=0;trial<48;trial=trial+1)begin
  count=trial%11;patches=0;
  for(k=0;k<108;k=k+1)delta[k*8+:8]=$random(seed);
  for(f=0;f<count;f=f+1)begin
   gid=trial%5==0?12:$unsigned($random(seed))%209;desc=S[0].b.patch_desc(gid);
   for(j=0;j<4;j=j+1)if(j<desc[31:28])begin ch=(desc>>(j*7))&127;if(ch<108)patches[f*108+ch]=1;end
  end
  if(trial>=44)begin count=10;patches={1080{1'b1}};delta=trial%2?{108{8'd255}}:864'd0;end
  start=1;@(negedge clk);start=0;timeout=0;
  while(finished!==3'b111)begin
   for(k=0;k<27;k=k+1)noise_delta[k*32+:32]=$random(seed);
   for(k=0;k<33;k=k+1)noise_patches[k*32+:32]=$random(seed);noise_patches[1079:1056]=$random(seed);
   @(negedge clk);timeout=timeout+1;checks=checks+3;
   if(timeout>100000)$fatal(1,"tracker timeout");
   if(trial%13==12 && timeout==200)begin rst=1;@(negedge clk);rst=0;start=1;@(negedge clk);start=0;end
  end
  repeat(3)@(negedge clk);
 end
 $display("PASS tracker cache:%0d cycle comparisons,48 zero..10-touch/overlap/shared-charge/dense/release/reset frames,production SNAP0 PIPE1 velocity and two legacy/snapshot variants,all points/strength/owners/notes/velocity/done unchanged",checks);$finish;
end
endmodule
