// Both engines run continuously but finish at different clocks within a frame.
// Commit completed PREVIOUS-frame samples together, 17 clocks after CE, before
// either PT8211 or external I2S consumes its next word. A source change cannot
// lose a valid pulse or double-fill the DAC buffer. Adds one sample of latency
// to the legacy path in a MATRIX32 build; legacy-only builds bypass this block.
module sample_source_mux(input clk,rst,ce,select_matrix,
 input signed[15:0]legacy_pcm,input legacy_valid,
 input signed[15:0]matrix_pcm,input matrix_valid,
 output reg signed[15:0]pcm,output reg valid);
 reg signed[15:0]legacy_hold,matrix_hold,legacy_frame,matrix_frame;
 reg selected,pending;reg[4:0]count;
 always @(posedge clk)begin
  if(rst)begin
   pcm<=0;valid<=0;legacy_hold<=0;matrix_hold<=0;legacy_frame<=0;matrix_frame<=0;
   selected<=0;pending<=0;count<=0;
  end else begin
   valid<=0;
   if(legacy_valid)legacy_hold<=legacy_pcm;
   if(matrix_valid)matrix_hold<=matrix_pcm;
   if(ce)begin
    legacy_frame<=legacy_hold;matrix_frame<=matrix_hold;selected<=select_matrix;pending<=1;count<=0;
   end else if(pending)begin
    if(count==15)begin pcm<=selected?matrix_frame:legacy_frame;valid<=1;pending<=0;end
    else count<=count+1'b1;
   end
  end
 end
endmodule
