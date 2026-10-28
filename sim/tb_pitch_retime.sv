`timescale 1ns/1ps
module tb_pitch_retime;
 reg clk=0,rst=1;always #5 clk=~clk;
 reg iv=0,en=0;reg signed[15:0]pcm=0;reg[15:0]wet=0;
 reg[1:0]decay=0,damping=0;
 wire signed[15:0]oa,ob;wire va,vb,ba,bb,ea,eb,aa,ab;
 wire[15:0]wa,wb;wire[1:0]da,db,pa,pb;
 room_reverb a(clk,rst,iv,pcm,en,wet,oa,va,ba,ea,aa,wa,decay,damping,da,pa);
 room_reverb_reference b(clk,rst,iv,pcm,en,wet,ob,vb,bb,eb,ab,wb,decay,damping,db,pb);
 reg den=0;reg[7:0]data=0;reg[1:0]ctrl=0;wire[9:0]ta,tb;
 dvi_tx_tmds_enc video_a(clk,rst,den,data,ctrl,ta);
 dvi_tx_tmds_enc_reference video_b(clk,rst,den,data,ctrl,tb);
 integer f,c,checks=0,heard=0;reg[31:0]rng=32'h20261027;
 always @(posedge clk)begin #1;
  if({oa,va,ba,ea,aa,wa,da,pa}!=={ob,vb,bb,eb,ab,wb,db,pb})$fatal(1,"reverb retime differs frame%0d cycle%0d",f,c);
  if(ta!==tb)$fatal(1,"TMDS retime differs frame%0d cycle%0d",f,c);
  checks=checks+1;if(va && oa!=pcm)heard=heard+1;
 end
 initial begin
  repeat(5)@(negedge clk);rst=0;
  for(f=0;f<120000;f=f+1)begin
   en=(f/10000)%3!=0;wet=(f/5000)%3==0?16'd32768:16'd8192;
   decay=(f/4000)%4;damping=(f/3500)%3;
   pcm=f<20000? (f%1100==0?16'sd32000:16'sd0):rng[15:0];
   for(c=0;c<16;c=c+1)begin
    iv=c==0;rst=f%17000==16999 && c==f%10;
    rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
    den=rng[3];data=rng[15:8];ctrl=rng[1:0];
    @(negedge clk);
   end
  end
  if(heard<100)$fatal(1,"no wet audio coverage");
  $display("PASS retime: %0d cycle comparisons,120000 reverb samples,all decay/damping,wet slew,enable,mid-frame reset,TMDS",checks);$finish;
 end
endmodule
