`timescale 1ns/1ps
module tb_physical_params_packed;
 GSR GSR(.GSRI(1'b1));
 reg clk=0;always #5 clk=~clk;
 reg[59:0]addresses=0;
 reg[81:0]reference[0:63];
 reg[819:0]prior;
 integer a,b,k,checks=0;
 natural35_synth #(.EXPRESSION(1),.EXPR_VOICES(10),.NOTE_TUNING(1),.FCW_WRITABLE(0)) dut(
  .clk(clk),.rst(1'b1),.ce(1'b0),.keys(35'd0),.timbre(2'd0),.volume(3'd0),
  .pitch_bend(16'd0),.physical_adsr(1'b0),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
  .a_n(16'd0),.d_n(16'd0),.s_lv(16'd0),.r_n(16'd0),.extra_gate(3'd0),.key_vel(280'd0),
  .expression_active(1'b1),.expression_fcw(320'd0),.expression_notes(60'd0),
  .expression_chromatic(addresses),.note_offsets(315'd0),.note_revision(16'd0));
 task verify;begin
  for(k=0;k<10;k=k+1)begin
   if(dut.physical_params[k*82+:82]!==reference[addresses[k*6+:6]])
    $fatal(1,"parameter word/latency mismatch voice=%0d address=%0d",k,addresses[k*6+:6]);
   checks=checks+1;
  end
 end endtask
 initial begin
  $readmemh("rom/expression_physical.hex",reference);
  @(posedge clk);#1;verify();
  for(a=0;a<64;a=a+1)for(b=0;b<64;b=b+1)begin
   @(negedge clk);
   for(k=0;k<10;k=k+1)addresses[k*6+:6]=(a+k*7)%64;
   @(posedge clk);#1;verify();prior=dut.physical_params;
   @(negedge clk);
   for(k=0;k<10;k=k+1)addresses[k*6+:6]=(b+k*11)%64;
   #1;if(dut.physical_params!==prior)$fatal(1,"lookup changed before clock");
   @(posedge clk);#1;verify();
  end
  $display("PASS packed physical parameters: %0d full 82-bit words, all 4096 address transitions, ten independent ports, exact read edge",checks);$finish;
 end
endmodule
