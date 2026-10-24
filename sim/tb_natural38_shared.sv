`timescale 1ns/1ps
module tb_natural38_shared;
GSR GSR(.GSRI(1'b1));
reg clk=0,rst=1,ce=0;always #10 clk=~clk;
reg[37:0]gate=0,enable=0;reg[31:0]notes[0:34],extras[0:2];
wire[1343:0]fcw;wire[671:0]pcm;wire[575:0]old_pcm;wire[63:0]extra_pcm;
genvar n;
generate for(n=0;n<42;n=n+1)begin
 if(n<35)assign fcw[n*32+:32]=notes[n];
 else if(n<38)assign fcw[n*32+:32]=extras[n-35];
 else assign fcw[n*32+:32]=0;
end endgenerate
natural38_piano_bank dut(clk,rst,ce,{4'd0,gate},{4'd0,enable},fcw,pcm);
natural35_piano_bank original(clk,rst,ce,{1'b0,gate[34:0]},{1'b0,enable[34:0]},{32'd0,fcw[1119:0]},old_pcm);
natural35_extra_piano_bank extra(clk,rst,ce,{1'b0,gate[37:35]},{1'b0,enable[37:35]},{32'd0,fcw[1215:1120]},extra_pcm);
wire[6:0]busy;
generate for(n=0;n<7;n=n+1)begin assign busy[n]=dut.ENG[n].ephase!=0;end endgenerate
integer f,j,c,last_busy,max_busy=0;
initial begin
 $readmemh("rom/natural35_fcw.hex",notes);$readmemh("rom/natural35_extra_fcw.hex",extras);
 repeat(5)@(negedge clk);rst=0;
 for(f=0;f<700;f=f+1)begin
  // Stable per-frame controls, retrigger/release, enable changes and all-on load.
  for(j=0;j<38;j=j+1)begin
   gate[j]=f<100 || ((f+j*17)%(137+j*3))<85;
   enable[j]=f<100 || ((f+j*19)%(211+j))<190;
  end
  ce=1;@(negedge clk);ce=0;last_busy=0;
  for(c=1;c<1024;c=c+1)begin @(negedge clk);if(|busy)last_busy=c;end
  if(|busy)$fatal(1,"six-slot deadline missed frame=%0d",f);
  if(last_busy>max_busy)max_busy=last_busy;
  if(pcm[607:0]!=={extra_pcm[47:0],old_pcm[559:0]})begin
   for(j=0;j<38;j=j+1)if(pcm[j*16+:16] !== (j<35?old_pcm[j*16+:16]:extra_pcm[(j-35)*16+:16]))$display("mismatch voice=%0d frame=%0d new=%h",j,f,pcm[j*16+:16]);
   $fatal(1,"sample equivalence failed");
  end
 end
 $display("PASS shared38: 26600 PCM samples bit-exact; max_busy=%0d clocks, deadline=1024",max_busy);$finish;
end
endmodule
