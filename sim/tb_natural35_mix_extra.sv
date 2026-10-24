`timescale 1ns/1ps
module tb_natural35_mix_extra;
reg clk=0,rst=1,valid=0;always #5 clk=~clk;
reg[607:0]samples=0;reg[2:0]volume=0;wire signed[15:0]out,old_out;wire done,clip,old_done;
reg ce=0;reg[37:0]gates=0;reg[303:0]velocity={38{8'd128}};
natural38_mix dut(clk,rst,valid,samples,volume,out,done,clip,ce,gates,velocity);
natural35_mix old(clk,rst,valid,samples[559:0],volume,old_out,old_done,,ce,gates[34:0],velocity[279:0]);
integer i,f,vg;reg signed[63:0]sum,expected;reg signed[15:0]s;
always @(negedge clk)if(!rst && done!==old_done)$fatal(1,"mixer latency changed");
initial begin
 repeat(4)@(negedge clk);rst=0;
 for(f=0;f<256;f=f+1)begin
  volume=f%8;sum=0;
  for(i=0;i<38;i=i+1)begin
   s=f<8?32767:f<16?-32768:$random;if(f>=128 && i>=35)s=0;
   samples[i*16+:16]=s;sum=sum+s;
  end
  case(volume)0:vg=0;1:vg=1;2:vg=2;3:vg=4;4:vg=8;5:vg=14;6:vg=18;7:vg=24;endcase
  expected=sum*3*vg;expected=(expected+256-(expected<0?1:0))>>>9;
  if(expected>32767)expected=32767;else if(expected< -32768)expected=-32768;
  valid=1;@(negedge clk);valid=0;wait(done);@(negedge clk);
  if(out!==expected[15:0])$fatal(1,"38voice mix case%0d got%0d expected%0d",f,out,expected);
  if(f>=128 && out!==old_out)$fatal(1,"original35 mix changed");
  @(negedge clk);
 end
 $display("PASS natural35 mix_extra:256 vectors,38 voice worst peaks,35voice exact preservation,same-cycle output");$finish;
end
endmodule
