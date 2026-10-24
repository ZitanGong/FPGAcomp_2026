// 35 playable pitches, 32 independently gated voice contexts. The 33rd held
// key waits; no held voice is stolen. Released slots may be reused only after
// gate=0 has reached at least one actual audio sample.
module matrix_allocator(input clk,rst,ce,input[34:0]keys,input[279:0]gains,
 output reg[31:0]gate,output reg[1023:0]fcw,output reg[255:0]gain,
 output reg[5:0]waiting,output reg busy,output reg[34:0]playing_keys,output[191:0]note_ids);
 reg[31:0]notes[0:34];initial $readmemh("rom/matrix35_fcw.hex",notes);
 reg[5:0]id[0:31];reg[31:0]next_gate,reuse_ready;
 reg[34:0]snapshot,previous,used;reg[279:0]vel;
 reg[5:0]key_idx;reg[4:0]slot,chosen;reg[2:0]state;
 reg[31:0]rom_q;integer i;
 genvar ni;generate for(ni=0;ni<32;ni=ni+1)begin: identity
  assign note_ids[ni*6+:6]=id[ni];
 end endgenerate
 always @(posedge clk)rom_q<=notes[key_idx<35?key_idx:0];
 always @(posedge clk)begin
  if(rst)begin
   gate<=0;playing_keys<=0;fcw<=0;gain<={32{8'd128}};next_gate<=0;reuse_ready<=32'hffffffff;
   snapshot<=0;previous<=0;used<=0;vel<=0;key_idx<=0;slot<=0;chosen<=0;
   state<=0;waiting<=0;busy<=0;
   for(i=0;i<32;i=i+1)id[i]<=63;
  end else begin
   if(ce)reuse_ready<=~gate;
   case(state)
    0:if(keys!=previous || (waiting!=0 && |(reuse_ready & ~gate)))begin
     snapshot<=keys;previous<=keys;vel<=gains;used<=0;next_gate<=gate;
     slot<=0;waiting<=0;busy<=1;state<=1;
    end
    1:begin
     if(gate[slot] && snapshot[id[slot]])used[id[slot]]<=1;
     else next_gate[slot]<=0;
     if(slot==31)begin key_idx<=0;slot<=0;state<=2;end else slot<=slot+1'b1;
    end
    2:begin
     if(key_idx==35)state<=6;
     else if(!snapshot[key_idx] || used[key_idx])key_idx<=key_idx+1'b1;
     else begin slot<=0;state<=3;end
    end
    3:begin
     if(!next_gate[slot] && reuse_ready[slot])begin chosen<=slot;state<=4;end
     else if(slot==31)begin waiting<=waiting+1'b1;key_idx<=key_idx+1'b1;state<=2;end
     else slot<=slot+1'b1;
    end
    4:state<=5;
    5:begin
     fcw[chosen*32+:32]<=rom_q;gain[chosen*8+:8]<=vel[key_idx*8+:8];
     id[chosen]<=key_idx;next_gate[chosen]<=1;used[key_idx]<=1;
     key_idx<=key_idx+1'b1;state<=2;
    end
    6:begin gate<=next_gate;playing_keys<=used;busy<=0;state<=7;end
    // Revisit held waiting keys as soon as released voices have sampled off.
    7:begin
     if(waiting!=0 && |(reuse_ready & ~gate))previous<=~snapshot;
     state<=0;
    end
    default:state<=0;
   endcase
  end
 end
endmodule
