`timescale 1ns/1ps
module tb_audio_xy_telemetry;
reg clk=0;always #5 clk=~clk;reg rst=1,valid=0,subscribe=0,enabled=0,take=0;
reg signed[15:0]pcm=0;reg[6:0]address=0;wire[7:0]data,seq;wire ready;
audio_xy_telemetry #(.CLK_HZ(10000)) dut(clk,rst,pcm,valid,subscribe,enabled,take,address,data,ready,seq);
integer sample_no=0,cycle=0,i,frames=0,at_ready=0,previous_start=-2000,comparisons=0;
reg[7:0]reference_history[0:15],expected[0:127];integer history_at=0;
function[7:0]quant(input signed[15:0]p);integer v;begin v=p/128;if(p<0 && p%128!=0)v=v-1;v=v+128;quant=v<0?0:v>255?255:v;end endfunction
always @(negedge clk)if(!rst)begin
 cycle=cycle+1;valid=(cycle%4)==0;
 if(valid)begin pcm=(sample_no%256)*257-32768;sample_no=sample_no+1;end
end
always @(posedge clk)if(!rst && valid)begin
 if(dut.state==1 && dut.decimate==0)begin
  expected[dut.point*2]=quant(pcm);expected[dut.point*2+1]=reference_history[history_at];
 end
 reference_history[history_at]=quant(pcm);history_at=(history_at+1)%16;
end
initial begin
 repeat(5)@(negedge clk);rst=0;subscribe=1;enabled=1;@(negedge clk);subscribe=0;
 repeat(3)begin
  wait(ready);@(negedge clk);at_ready=cycle;frames=frames+1;
  if(seq!=frames)$fatal(1,"sequence");
  if(cycle-previous_start<1250)$fatal(1,"8 Hz limit violated");previous_start=cycle;
  for(i=0;i<128;i=i+1)begin
   address=i;repeat(2)@(negedge clk);
   if(data!==expected[i])$fatal(1,"PCM pair byte %0d got %0d expected %0d",i,data,expected[i]);comparisons=comparisons+1;
  end
  // A stalled receiver must retain every byte even while live PCM changes.
  repeat(200)@(negedge clk);
  for(i=0;i<128;i=i+1)begin address=i;repeat(2)@(negedge clk);if(data!==expected[i])$fatal(1,"snapshot overwritten");end
  take=1;@(negedge clk);take=0;@(negedge clk);if(ready)$fatal(1,"consume did not clear");
 end
 enabled=0;subscribe=1;@(negedge clk);subscribe=0;repeat(1500)@(negedge clk);
 if(ready)$fatal(1,"disabled stream restarted");
 // Lost subscription must expire locally, even when the receiver stalls.
 enabled=1;subscribe=1;@(negedge clk);subscribe=0;wait(ready);
 repeat(21000)@(negedge clk);if(dut.lease!=0)$fatal(1,"subscription lease did not expire");
 take=1;@(negedge clk);take=0;repeat(1500)@(negedge clk);if(ready)$fatal(1,"expired subscription recaptured");
 $display("PASS live XY: %0d real PCM bytes, 16-sample delay, fixed saturation, coherent held frames, 8 Hz limit, disable and local two-second lease expiry",comparisons);$finish;
end
initial begin #3000000;$fatal(1,"watchdog");end
endmodule
