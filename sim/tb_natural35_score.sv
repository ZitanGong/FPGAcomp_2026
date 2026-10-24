`timescale 1ns/1ps
module tb_natural35_score;
reg clk=0,rst=1,ce=0,run=0;always #5 clk=~clk;
wire[37:0]gate;wire[19:0]elapsed;wire done;
natural35_score_player dut(clk,rst,ce,run,gate,elapsed,done);
reg[63:0]gold[0:2047];reg[19:0]now_ms=0;
integer e,n,seen=0,extras=0,cycles;
initial begin
 $readmemh("rom/song_normal_full.hex",gold);
 repeat(4)@(negedge clk);rst=0;run=1;
 // One exact second at the real sample rate, within a sample's quantization.
 ce=1;repeat(51270)@(negedge clk);ce=0;
 if(elapsed!=1000)$fatal(1,"clock drift: expected1000ms got%0d",elapsed);
 rst=1;@(negedge clk);rst=0;force dut.elapsed_ms=now_ms;
 for(e=0;e<2019;e=e+1)begin
  if(e==2018)begin now_ms=gold[e][63:44]-1;repeat(3)@(negedge clk);if(done)$fatal(1,"last note cut early");end
  now_ms=gold[e][63:44];n=gold[e][43:38];
  cycles=0;
  while(dut.idx<=e)begin @(negedge clk);cycles=cycles+1;if(cycles>10)$fatal(1,"event not scheduled %0d",e);end
  if(dut.held!==gold[e][37:0])$fatal(1,"pitch mask mismatch at event%0d",e);
  if(n>=35 && n<38)extras=extras+1;if(n<38)seen=seen+1;
 end
 // Last-event state must not be declared done before its end time.
 now_ms=204061;ce=1;repeat(4)@(negedge clk);
 if(!done)$fatal(1,"score did not finish");
 run=0;@(negedge clk);if(gate!=0)$fatal(1,"stop did not release");
 $display("PASS natural35 score:%0d original events,%0d extra-pitch events,exact1s clock,full final duration",seen,extras);$finish;
end
endmodule
