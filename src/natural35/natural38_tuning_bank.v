// Control-rate shared multiplier. No audio samples pass through this unit.
// Compute 38 frequency increments, then commit a coherent bank at sample CE.
// Composes global and per-note ratios, sharing one multiply datapath.
// Parameter response: <= 230 clocks plus at most two sample boundaries.
// Notes, PCM-valid and the 1024-cycle audio schedule are never delayed.
module natural38_tuning_bank(input clk,rst,ce,input signed[15:0]bend,
 output reg[1215:0]tuned,output reg busy,input[314:0]note_offsets,input[15:0]revision);
reg[31:0]notes[0:34];reg[31:0]extra[0:2];
initial begin $readmemh("rom/natural35_fcw.hex",notes);$readmemh("rom/natural35_extra_fcw.hex",extra);end
wire[31:0]base[0:37];genvar g;
generate for(g=0;g<38;g=g+1)begin: B
 if(g<35)assign base[g]=notes[g];else assign base[g]=extra[g-35];
end endgenerate
wire[1215:0]shadow;reg[5:0]idx;
reg[15:0]ratio_rom[0:511] /* synthesis syn_romstyle="block_rom" */;
reg signed[15:0]ratio_q;
// Nine-bit modular addition maps signed -200..200 to ROM addresses 0..400.
wire[8:0]ratio_address=note_offsets[idx*9+:9]+9'd200;
initial $readmemh("rom/note_cents.hex",ratio_rom);
always @(posedge clk)ratio_q<=ratio_rom[ratio_address];
reg signed[15:0]latched,applied;
// A monotonic control revision replaces two 560-bit snapshots/comparators.
// The coherent-bank commit is retried if a note changes during computation.
// 16-bit wrap requires >65535 writes; a scan/commit finishes in <2048 clocks.
reg[15:0]scan_revision,applied_revision;
reg applied_valid;
reg signed[15:0]multiplier;
reg[2:0]state;
reg[31:0]base_q;
reg signed[48:0]product;
wire signed[48:0]delta=product>>>15;
// Each pending entry has a constant read port. Spell out scalar registers:
// a multi-read inferred RAM would replicate 38 times on this device.
generate for(g=0;g<38;g=g+1)begin: PENDING
 reg[31:0]value;
 always @(posedge clk)if(!rst && state==2 && idx==g)value<=base_q+delta[31:0];
 assign shadow[g*32+:32]=value;
end endgenerate
integer i;
always @(posedge clk)begin
 if(rst)begin
  // Shadow is never observable until all 38 entries have been computed.
  // Only the published bank needs reset values; a restart rewrites shadow.
  for(i=0;i<38;i=i+1)tuned[i*32+:32]<=base[i];
  applied_valid<=0;scan_revision<=0;applied_revision<=0;multiplier<=0;idx<=0;latched<=0;applied<=0;state<=0;busy<=0;base_q<=0;product<=0;
 end else case(state)
  0:if(!applied_valid || bend!=applied || revision!=applied_revision)begin scan_revision<=revision;latched<=bend;idx<=0;busy<=1;state<=1;end
  1:begin base_q<=base[idx];multiplier<=latched;state<=4;end
  4:begin product<=$signed({1'b0,base_q})*multiplier;state<=5;end
  5:begin base_q<=base_q+delta[31:0];multiplier<=idx<35?ratio_q:16'sd0;state<=6;end
  6:begin product<=$signed({1'b0,base_q})*multiplier;state<=2;end
  2:begin
    if(idx==37)state<=3;else begin idx<=idx+1'b1;state<=1;end
  end
  3:if(bend!=latched || revision!=scan_revision)begin scan_revision<=revision;latched<=bend;idx<=0;state<=1;end
    else if(ce)begin
     tuned<=shadow;
     applied_valid<=1;applied_revision<=scan_revision;applied<=latched;busy<=0;state<=0;
    end
 endcase
end
endmodule
