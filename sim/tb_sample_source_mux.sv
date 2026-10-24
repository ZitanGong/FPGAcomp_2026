`timescale 1ns/1ps
module tb_sample_source_mux;
 reg clk=0,rst=1,select_matrix=0;always #5 clk=~clk;
 wire ce,ce_fixed,ce_external;wire[15:0]pcm;wire valid;
 reg[9:0]phase=0;reg started=0;reg lv=0,mv=0;
 reg[15:0]lp=0,mp=0;integer tag=0,offset,failures=0,first_failure=-1;
 wire raw_under,raw_over,fixed_under,fixed_over,external_under,external_over;
 pt8211_tx raw(.clk(clk),.rst(rst),.pcm(select_matrix?mp:lp),.valid(select_matrix?mv:lv),.bclk(),.ws(),.sd(),.ce(ce),.underrun(raw_under),.overrun(raw_over));
 sample_source_mux dut(clk,rst,ce,select_matrix,lp,lv,mp,mv,pcm,valid);
 pt8211_tx fixed_tx(.clk(clk),.rst(rst),.pcm(pcm),.valid(valid),.bclk(),.ws(),.sd(),.ce(ce_fixed),.underrun(fixed_under),.overrun(fixed_over));
 i2s_tx ext_tx(.clk(clk),.rst(rst),.pcm(pcm),.valid(valid),.bclk(),.lrck(),.sd(),.mclk(),.ce(ce_external),.underrun(external_under),.overrun(external_over));
 reg[15:0]expected;
 always @(posedge clk)if(rst)expected<=0;else if(ce)expected<=started?(select_matrix?1000+tag:tag):0;
 always @(negedge clk)if(!rst && valid && pcm!==expected)$fatal(1,"common source changed sample value got=%0d expected=%0d",pcm,expected);
 always @(posedge clk)begin
  if(rst)begin phase<=0;started<=0;lv<=0;mv<=0;lp<=0;mp<=0;tag<=0;end
  else begin
   lv<=0;mv<=0;
   if(ce)begin phase<=0;started<=1;tag<=tag+1;end
   else phase<=phase+1'b1;
   if(started && phase==8)begin lp<=tag;lv<=1;end
   if(started && phase==513)begin mp<=1000+tag;mv<=1;end
  end
 end
 task frames(input integer n);repeat(n)begin @(posedge ce);@(negedge ce);end endtask
 initial begin
 for(offset=0;offset<1024;offset=offset+1)begin
  @(negedge clk);rst=1;select_matrix=0;repeat(4)@(negedge clk);rst=0;
  frames(3);repeat(offset)@(negedge clk);select_matrix=1;frames(3);
  repeat(offset)@(negedge clk);select_matrix=0;frames(3);
  if(fixed_under || fixed_over || external_under || external_over)$fatal(1,"framed mux transport failure at offset %0d",offset);
  if(raw_under || raw_over)begin failures=failures+1;if(first_failure<0)first_failure=offset;end
 end
 if(failures==0)$fatal(1,"raw-mux race was not reproduced");
 $display("PASS sample mux: all1024 mode-switch phases, PT8211+I2S no under/overrun; raw-mux failure reproduced at %0d phases, first=%0d",failures,first_failure);$finish;
 end
 initial begin #150000000;$fatal(1,"sample mux timeout");end
endmodule
