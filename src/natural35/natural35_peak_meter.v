// Display-only output peak meter. 0 = silence / <= -60 dBFS, 60 = 0 dBFS.
// 128-sample peak windows; serial threshold scan avoids a wide priority tree.
// Instant attack, ~20 ms hold, then 1 dB / ~10 ms decay. No audio feedback.
module natural35_peak_meter(input clk,rst,valid,input signed[15:0]pcm,output reg[5:0]level);
reg[15:0]peak,captured;reg[6:0]count;
reg[15:0]threshold[0:63];reg[15:0]threshold_q;
reg[5:0]index,result;reg[1:0]state,decay;reg[3:0]hold_count;
wire[15:0]magnitude=pcm[15]?-pcm:pcm;
initial $readmemh("rom/natural35_meter_threshold.hex",threshold);
always @(posedge clk) threshold_q<=threshold[index];
always @(posedge clk)begin
 if(rst)begin peak<=0;captured<=0;count<=0;index<=0;result<=0;state<=0;level<=0;decay<=0;hold_count<=0;end
 else begin
  if(valid)begin
   count<=count+1'b1;
   if(count==127)begin captured<=magnitude>peak?magnitude:peak;peak<=0;index<=0;result<=0;state<=1;end
   else if(magnitude>peak)peak<=magnitude;
  end
  case(state)
   1:state<=2;
   2:begin
    if(captured>=threshold_q)result<=index;
    if(index==60)state<=3;
    else begin index<=index+1'b1;state<=1;end
   end
   3:begin
    state<=0;
    if(result>=level && result!=0)begin level<=result;hold_count<=8;decay<=0;end
    else if(hold_count!=0)hold_count<=hold_count-1'b1;
    else begin decay<=decay+1'b1;if(decay==3 && level!=0)level<=level-1'b1;end
   end
  endcase
 end
end
endmodule
