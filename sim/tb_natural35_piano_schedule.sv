`timescale 1ns/1ps
module tb_natural35_piano_schedule;
reg clk=0,rst=1,ce=0;reg[3:0]gate=0,enable=15;always #10 clk=~clk;
reg[31:0]notes[0:34];wire[575:0]pcm;wire[1151:0]fcw;
genvar n;generate for(n=0;n<36;n=n+1)begin assign fcw[n*32+:32]=n<35?notes[n]:0;end endgenerate
natural35_piano_bank dut(clk,rst,ce,{32'd0,gate},{32'd0,enable},fcw,pcm);
wire signed[15:0]r0,r1,r2,r3;wire[3:0]ref_busy;
piano_modal #(.MODE_FILE("rom/piano_04.hex"),.NOISE_SEED(16'hace1^16'd391)) a(clk,rst,ce,enable[0],gate[0],notes[0],r0,ref_busy[0]);
piano_modal #(.MODE_FILE("rom/piano_05.hex"),.NOISE_SEED(16'hace1^16'd348)) b(clk,rst,ce,enable[1],gate[1],notes[1],r1,ref_busy[1]);
piano_modal #(.MODE_FILE("rom/piano_06.hex"),.NOISE_SEED(16'hace1^16'd310)) c(clk,rst,ce,enable[2],gate[2],notes[2],r2,ref_busy[2]);
piano_modal #(.MODE_FILE("rom/piano_00.hex"),.NOISE_SEED(16'hace1^16'd293)) d(clk,rst,ce,enable[3],gate[3],notes[3],r3,ref_busy[3]);
integer f;initial begin
$readmemh("rom/natural35_fcw.hex",notes);repeat(5)@(negedge clk);rst=0;
for(f=0;f<2000;f=f+1)begin
 gate[0]=(f%311)<180;gate[1]=(f%237)<100;gate[2]=(f%419)<350;gate[3]=(f%157)<50;
 enable[0]=(f%601)<550;enable[1]=(f%487)<400;enable[2]=(f%809)<700;enable[3]=(f%337)<280;
 ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);
 if(pcm[63:0]!=={r3,r2,r1,r0})$fatal(1,"piano sample mismatch frame %0d",f);
 if(dut.ENG[0].ephase!=0)$fatal(1,"four-piano deadline missed");
end
$display("PASS natural35 piano scheduling: 8000 PCM samples with independent gates/enables match modal engines, four voices finish within1024 clocks");$finish;end
endmodule
