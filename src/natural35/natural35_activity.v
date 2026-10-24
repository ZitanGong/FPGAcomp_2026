// Recent per-voice signal activity, NOT an FFT or a calibrated loudness meter.
// Serial observation, one voice/clock, does not feed the audio datapath.
module natural35_activity(input clk,rst,valid,input[559:0]samples,input[2:0]volume,
 output reg[34:0]active);
reg busy;reg[5:0]index;reg[8:0]window_count;reg[34:0]seen;
wire signed[15:0]sample=samples[index*16+:16];
always @(posedge clk)begin
 if(rst)begin busy<=0;index<=0;window_count<=0;seen<=0;active<=0;end
 else begin
  if(volume==0)begin active<=0;seen<=0;end
  if(valid && !busy)begin busy<=1;index<=0;end
  else if(busy)begin
   if(volume!=0 && (sample>8 || sample< -8))seen[index]<=1;
   if(index==34)begin busy<=0;window_count<=window_count+1'b1;end
   else index<=index+1'b1;
  end else if(window_count==511)begin
   active<=volume==0?35'd0:seen;seen<=0;window_count<=0;
  end
 end
end
endmodule
