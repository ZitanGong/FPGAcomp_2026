`timescale 1ns/1ps
module tb_expression_legacy;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=1,ce=0;always #5 clk=~clk;
 reg[1:0]timbre=0;reg[2:0]volume=7;
 reg[34:0]keys=0;reg[279:0]velocity={35{8'd96}};
 wire[31:0]pcm;wire[1:0]valid,clip;
 genvar g;
 generate for(g=0;g<2;g=g+1)begin: S
  // Compare the original fixed-key elaboration with the new expression
  // hardware present but inactive, including every physical voice output.
  natural35_synth #(.EXPRESSION(g),.FCW_WRITABLE(0),.PIANO_FIXED_FCW(1),.OUTER_ADSR(1),.VEL_EN(1),.SHIFT(6),.GAIN(3)) core(
   .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(volume),
   .pitch_bend(16'sd0),.physical_adsr(1'b1),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
   .a_n(16'd3),.d_n(16'd5),.s_lv(16'd20000),.r_n(16'd7),
   .pcm(pcm[g*16+:16]),.valid(valid[g]),.clip(clip[g]),
   .extra_gate(3'd0),.key_vel(velocity),.recent_activity(),
   .expression_active(1'b0),.expression_fcw(128'd0),.expression_notes(24'd0));
 end endgenerate
 integer f,c,checks=0,heard=0;
 always @(negedge clk)if(!rst)begin
  checks=checks+1;
  if({pcm[15:0],valid[0],clip[0],S[0].core.voices}!=={pcm[31:16],valid[1],clip[1],S[1].core.voices})
   $fatal(1,"fixed-key engine changed with expression hardware present frame%0d cycle%0d",f,c);
  if(valid[0] && pcm[15:0]!=0)heard=heard+1;
 end
 initial begin
  repeat(5)@(negedge clk);rst=0;
  for(f=0;f<256;f=f+1)begin
   timbre=f/64;volume=(f/8)%8;keys=f%16<8?35'h7ffffffff:0;
   ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);
  end
  if(heard<100)$fatal(1,"missing audible coverage");
  $display("PASS expression legacy: %0d cycle comparisons, all35 gates, four timbres, eight volumes, release/retrigger",checks);$finish;
 end
 initial begin #3000000;$fatal(1,"timeout");end
endmodule
