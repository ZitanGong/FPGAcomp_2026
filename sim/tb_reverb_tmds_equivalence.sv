`timescale 1ns/1ps
module tb_tmds_equivalence;
reg clk=0,rst=1,den=0;always #5 clk=~clk;
reg[7:0]data=0;reg[1:0]ctrl=0;wire[9:0]a,b;
reg[8:0]fc;reg[7:0]fd;reg fe=1;reg[1:0]fu=0;
integer c,d,k,seed=20261026,count=0;
dvi_tx_tmds_enc na(clk,rst,den,data,ctrl,a);
dvi_tx_tmds_enc_reference nb(clk,rst,den,data,ctrl,b);
initial begin
 force na.cnt_q=fc;force nb.cnt_q=fc;force na.data_reg=fd;force nb.data_reg=fd;
 force na.den_reg=fe;force nb.den_reg=fe;force na.ctrl_reg=fu;force nb.ctrl_reg=fu;
 for(c=0;c<512;c=c+1)for(d=0;d<256;d=d+1)begin
  fc=c;fd=d;#1;
  if({na.tmds_int,na.cnt_d}!=={nb.tmds_int,nb.cnt_d})$fatal(1,"TMDS combination counter%0d data%0d",c,d);
  count=count+1;
 end
 fe=0;for(c=0;c<4;c=c+1)begin fu=c;#1;
  if({na.tmds_int,na.cnt_d}!=={nb.tmds_int,nb.cnt_d})$fatal(1,"TMDS control");end
 release na.cnt_q;release nb.cnt_q;release na.data_reg;release nb.data_reg;
 release na.den_reg;release nb.den_reg;release na.ctrl_reg;release nb.ctrl_reg;
 repeat(3)@(negedge clk);rst=0;
 for(k=0;k<200000;k=k+1)begin
  @(negedge clk);rst=($unsigned($random(seed))%811)==0;den=$random(seed);data=$random(seed);ctrl=$random(seed);
  @(posedge clk);#1;
  if({a,na.cnt_q}!=={b,nb.cnt_q})$fatal(1,"TMDS serial pixel timing changed");
  count=count+1;
 end
 $display("PASS TMDS:%0d comparisons,all256 bytes x512 disparity states,control symbols,200000 clocked pixels/reset,identical output cycle",count);$finish;
end
endmodule
