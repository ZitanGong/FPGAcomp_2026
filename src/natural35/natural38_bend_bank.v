// Control-rate shared multiplier. No audio samples pass through this unit.
// Compute 38 frequency increments, then commit a coherent bank at sample CE.
// Parameter response: <= 118 fabric clocks plus at most two sample boundaries.
// Notes, PCM-valid and the 1024-cycle audio schedule are never delayed.
module natural38_bend_bank(input clk,rst,ce,input signed[15:0]bend,
 output reg[1215:0]tuned,output reg busy);
reg[31:0]notes[0:34];reg[31:0]extra[0:2];
initial begin $readmemh("rom/natural35_fcw.hex",notes);$readmemh("rom/natural35_extra_fcw.hex",extra);end
wire[31:0]base[0:37];genvar g;
generate for(g=0;g<38;g=g+1)begin: B
 if(g<35)assign base[g]=notes[g];else assign base[g]=extra[g-35];
end endgenerate
reg[31:0]shadow[0:37];reg[5:0]idx;
reg signed[15:0]latched,applied;
reg[1:0]state;
reg[31:0]base_q;
reg signed[48:0]product;
wire signed[48:0]delta=product>>>15;
integer i;
always @(posedge clk)begin
 if(rst)begin
  for(i=0;i<38;i=i+1)begin tuned[i*32+:32]<=base[i];shadow[i]<=base[i];end
  idx<=0;latched<=0;applied<=0;state<=0;busy<=0;base_q<=0;product<=0;
 end else case(state)
  0:if(bend!=applied)begin latched<=bend;idx<=0;busy<=1;state<=1;end
  1:begin base_q<=base[idx];product<=$signed({1'b0,base[idx]})*$signed(latched);state<=2;end
  2:begin shadow[idx]<=base_q+delta[31:0];
    if(idx==37)state<=3;else begin idx<=idx+1'b1;state<=1;end
  end
  3:if(bend!=latched)begin latched<=bend;idx<=0;state<=1;end
    else if(ce)begin
     for(i=0;i<38;i=i+1)tuned[i*32+:32]<=shadow[i];
     applied<=latched;busy<=0;state<=0;
    end
 endcase
end
endmodule
