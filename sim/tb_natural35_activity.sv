`timescale 1ns/1ps
module tb_natural35_activity;
reg clk=0,rst=1,valid=0;always #10 clk=~clk;
reg[559:0]samples=0;reg[2:0]volume=5;wire[34:0]active;
natural35_activity a(clk,rst,valid,samples,volume,active);
task frame;begin valid=1;@(negedge clk);valid=0;repeat(50)@(negedge clk);end endtask
integer i;
initial begin
 repeat(4)@(negedge clk);rst=0;
 samples[34*16+:16]=-16'sd100;
 for(i=0;i<511;i=i+1)frame();
 if(active!==(35'd1<<34))$fatal(1,"35th voice activity missing");
 samples=0;for(i=0;i<511;i=i+1)frame();
 if(active!=0)$fatal(1,"silent tails did not clear");
 samples[0+:16]=16'd200;for(i=0;i<511;i=i+1)frame();
 if(active!=1)$fatal(1,"first voice missing");
 volume=0;repeat(2)@(negedge clk);if(active!=0)$fatal(1,"mute did not clear");
 $display("PASS natural35 activity: both edge voices, nonzero tails, silence expiry, mute");$finish;
end
endmodule
