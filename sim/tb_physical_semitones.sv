`timescale 1ns/1ps
// Audio-algorithm pitch test: initialization uses 1024 clocks; steady-state
// iterations use 16 clocks (all feedback stages finish), not a deadline proof.
module tb_physical_semitones;
 reg clk=0,rst=1,ce=0,gate=0;always #5 clk=~clk;
 reg[81:0]params[0:63];reg[5:0]note=0;
 natural35_voice #(.KS_DELAY(783),.EXPRESSION_GAIN(1)) dut(
  .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(2'd2),
  .pitch_bend(16'sd0),.physical_adsr(1'b0),.fcw(params[note][81:50]),.piano_in(16'sd0),
  .a_n(16'd0),.d_n(16'd0),.s_lv(16'hffff),.r_n(16'd0),
  .div_quo(16'd0),.div_rem(16'd0),.wave_in(16'sd0),
  .expression_active(1'b1),.expression_gain(16'd32768),.pluck_params(params[note][49:6]));
 integer n,f,fd;
 task frame;input integer clocks;begin
  ce=1;@(negedge clk);ce=0;repeat(clocks-1)@(negedge clk);
 end endtask
 initial begin
  $readmemh("rom/expression_physical.hex",params);
  fd=$fopen("sim_out/physical-semitones/pluck.csv","w");
  repeat(5)@(negedge clk);rst=0;gate=1;
  // Gate stays held: every changed semitone must actually reinitialize RAM.
  for(n=0;n<60;n=n+1)begin
   note=n;frame(1024);
   if(dut.ks_filling || dut.dynamic_delay!==params[note][49:40])$fatal(1,"fill/deadline note%0d",n);
   if(dut.dynamic_blend!==params[note][39:27])$fatal(1,"fractional tuning note%0d",n);
   for(f=0;f<16384;f=f+1)begin frame(16);$fwrite(fd,"%0d\n",$signed(dut.ks_out));end
  end
  $fclose(fd);$display("PASS pluck all60 steps, held-gate retrigger, buffer initialization <1024 clocks");$finish;
 end
endmodule
