`timescale 1ns/1ps
module tb_film_frontend;
 reg clk=0,rst=1;always #5 clk=~clk;
 reg[1943:0]raw=0;reg[8:0]fresh=0;
 wire[8:0]calibrated;wire[2:0]error;wire[209:0]points;wire[20:0]notes;
 wire[79:0]velocity;wire done;integer i,n;
 touch_patch_frontend #(.CLK_HZ(52500000),.PIPELINED_READ(1),.VELOCITY_EN(1),.FILM(1)) dut(
  .clk(clk),.rst(rst),.raw(raw),.ready(9'h1ff),.fault(9'd0),.fresh(fresh),.oor(108'd0),
  .calibrated(calibrated),.error(error),.points(points),.notes(notes),.done(done),.track_velocity(velocity));
 task commit;begin
  @(negedge clk);fresh=511;@(negedge clk);fresh=0;
  wait(dut.input_stage.busy);wait(dut.input_stage.done);@(negedge clk);
 end endtask
 task frame(input integer level,input integer want);begin
  raw[16*18+:18]={10'(400-level),8'd100};commit();wait(done);@(negedge clk);
  if(error)$fatal(1,"film detector error %0d",error);
  if(want==0 && (points!=0 || notes!=0))$fatal(1,"noise/release triggered note level=%0d",level);
  if(want!=0 && (points==0 || notes==0 || velocity[7:0]!=want))$fatal(1,"film level %0d expected gain %0d actual %0d points=%h notes=%h level=%d count=%d healthy=%b",level,want,velocity[7:0],points,notes,dut.job_level[16*8+:8],dut.count,dut.job_healthy[16]);
 end endtask
 initial begin
  for(i=0;i<108;i=i+1)raw[i*18+:18]={10'd400,8'd100};
  repeat(4)@(negedge clk);rst=0;
  // A weak covered touch must not be learned as idle during calibration.
  raw[16*18+:18]={10'd393,8'd100};repeat(70)commit();
  if(calibrated[1])$fatal(1,"film touch learned as idle");
  raw[16*18+:18]={10'd400,8'd100};repeat(64)commit();
  if(calibrated!=511)$fatal(1,"calibration failed");
  frame(0,0);frame(3,0);frame(7,0);frame(8,32);frame(16,56);frame(24,80);frame(32,104);frame(40,128);frame(64,128);frame(0,0);
  // Broad low-level noise also stays below the strong-contact threshold.
  for(i=0;i<108;i=i+1)raw[i*18+:18]={10'd397,8'd100};frame(3,0);
  $display("PASS film frontend: calibration protection, noise rejection, low threshold, full-scale gain and release");$finish;
 end
 initial begin #100000000;$fatal(1,"film timeout");end
endmodule
