// Store only signed cents; frequency-ratio lookup is shared by the scan engine.
// The current and saved banks use 630 bits rather than duplicated 25-bit entries.
module natural35_note_tuning(input clk,rst,input we,input[5:0]index,
 input signed[15:0]cents,input[5:0]read_index,
 output signed[15:0]read_cents,output[314:0]offsets,input[5:0]ui_index,output signed[15:0]ui_cents,
 input[1:0]snapshot_action,output reg[15:0]revision);
 reg signed[8:0]values[0:34];reg signed[8:0]saved_values[0:34];reg saved_valid;
 wire valid_write=we && index<6'd35 && cents>=-16'sd200 && cents<=16'sd200;
 integer i;genvar g;
 assign read_cents=read_index<35?{{7{values[read_index][8]}},values[read_index]}:16'd0;
 assign ui_cents=ui_index<35?{{7{values[ui_index][8]}},values[ui_index]}:16'd0;
 generate for(g=0;g<35;g=g+1)begin: OFFSET assign offsets[g*9+:9]=values[g];end endgenerate
 always @(posedge clk)begin
  if(rst)begin
   for(i=0;i<35;i=i+1)values[i]<=0;
   saved_valid<=0;revision<=0;
  end else begin
   if(valid_write)values[index]<=cents[8:0];
   if(valid_write || snapshot_action==3 || (snapshot_action==2 && saved_valid))revision<=revision+1'b1;
   if(snapshot_action==1)begin
    saved_valid<=1;
    for(i=0;i<35;i=i+1)saved_values[i]<=valid_write && index==i?cents[8:0]:values[i];
   end
   if(snapshot_action==2 && saved_valid)
    for(i=0;i<35;i=i+1)values[i]<=saved_values[i];
   if(snapshot_action==3)
    for(i=0;i<35;i=i+1)values[i]<=0;
  end
 end
endmodule
