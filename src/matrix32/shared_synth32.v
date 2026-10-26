// 32 independent DDS phases, frequencies, envelopes and onset gains. Arithmetic
// is time-multiplexed WITHIN one sample, not alternating audible voice frames.
// First 32-voice implementation provides sine/organ; legacy piano/pluck stay in
// the original engine. It never substitutes a toy piano for the fitted model.
module shared_synth32 #(parameter INDEXED=0)(input clk,rst,ce,input[31:0]gate,input[1023:0]fcw,
 input[255:0]gain,input organ,input[2:0]volume,
 output reg signed[15:0]pcm,output reg valid,output reg overrun,
 output reg[31:0]active,input[191:0]note_ids,input expression_mode,input[127:0]expression_fcw);
 reg[4:0]idx;reg[31:0]old_gate,gates;reg[255:0]velocities;
 reg signed[15:0]sine[0:1023] /* synthesis syn_romstyle="block_rom" */;
 initial $readmemh("rom/piano_sine.hex",sine);
 reg[55:0]ctx_mem[0:31] /* synthesis syn_ramstyle="block_ram" */;
 reg[55:0]ctx_q;reg[31:0]ctx_valid,step_q;
 wire[31:0]phase_value=ctx_valid[idx]?ctx_q[31:0]:32'd0;
 wire[15:0]env_value=ctx_valid[idx]?ctx_q[47:32]:16'd0;
 wire[7:0]strike_value=ctx_valid[idx]?ctx_q[55:48]:8'd128;
 wire[7:0]next_strike=gates[idx] && !old_gate[idx] ? (velocities[idx*8+:8]>128?128:velocities[idx*8+:8]) : strike_value;
 // synthesis translate_off
 wire[31:0]phase[0:31];genvar pi;generate for(pi=0;pi<32;pi=pi+1)begin: debug_phase
  assign phase[pi]=ctx_valid[pi]?ctx_mem[pi][31:0]:32'd0;
 end endgenerate
 // synthesis translate_on
 reg[1023:0]pitches;
 reg[191:0]ids;reg expr;reg[127:0]expr_pitches;
 reg[31:0]notes[0:34];initial $readmemh("rom/matrix35_fcw.hex",notes);
 reg[3:0]state;reg[1:0]harmonic;reg organ_q;
 reg[2:0]volume_q;reg[31:0]p;reg[15:0]e;reg[7:0]g;
 reg[9:0]address;reg signed[15:0]q;
 reg signed[20:0]wave;reg signed[37:0]envelope_product;
 reg signed[46:0]gain_product;reg signed[23:0]sum;
 wire[16:0]attack={1'b0,env_value}+(organ_q?17'd256:17'd1285);
 wire[15:0]level=gates[idx] ? (!old_gate[idx] ? (organ_q?16'd256:16'd1285) :
   (attack[16]?16'hffff:attack[15:0])) : (env_value>13?env_value-16'd13:16'd0);
 wire[31:0]hp=harmonic==0?p:harmonic==1?(p<<1):harmonic==2?(p+(p<<1)):(p<<2);
 wire[5:0]key_id=ids[idx*6+:6];
 wire[31:0]step_fcw=INDEXED ? (expr ? (idx<4?expr_pitches[idx*32+:32]:32'd0) : (key_id<35?notes[key_id]:32'd0)) : pitches[idx*32+:32];
 wire signed[23:0]next_sum=sum+(gain_product>>>26);
 wire signed[27:0]output_gain=$signed(next_sum)*$signed({1'b0,volume_q});
 integer i;
 always @(posedge clk)q<=sine[address];
 always @(posedge clk)begin
  step_q<=step_fcw;
  if(!rst && state==1)ctx_mem[idx]<={next_strike,level,((!old_gate[idx] && gates[idx]?32'd0:phase_value)+step_q)};
  else ctx_q<=ctx_mem[idx];
 end
 always @(posedge clk)begin
  if(rst)begin
   pcm<=0;valid<=0;overrun<=0;active<=0;old_gate<=0;gates<=0;pitches<=0;velocities<=0;
   idx<=0;state<=0;ctx_valid<=0;harmonic<=0;organ_q<=0;volume_q<=0;p<=0;e<=0;g<=0;
   address<=0;wave<=0;envelope_product<=0;gain_product<=0;sum<=0;
   ids<=0;expr<=0;expr_pitches<=0;
   
  end else begin
   valid<=0;
   if(ce && state!=0)overrun<=1;
   case(state)
    0:if(ce)begin
     gates<=gate;pitches<=fcw;velocities<=gain;organ_q<=organ;volume_q<=volume;
     ids<=note_ids;expr<=expression_mode;expr_pitches<=expression_fcw;
     idx<=0;sum<=0;state<=8;
    end
    1:begin
     p<=!old_gate[idx] && gates[idx]?32'd0:phase_value;
     ctx_valid[idx]<=1;
     e<=level;active[idx]<=level!=0;
     
     g<=next_strike;
     old_gate[idx]<=gates[idx];harmonic<=0;wave<=0;state<=2;
    end
    2:begin address<=hp[31:22];state<=3;end
    3:state<=4;
    4:begin
     wave<=wave+($signed(q)>>>harmonic);
     if(!organ_q || harmonic==3)state<=5;
     else begin harmonic<=harmonic+1'b1;state<=2;end
    end
    5:begin envelope_product<=($signed(wave)*$signed({1'b0,e}));state<=6;end
    6:begin gain_product<=($signed(envelope_product)*$signed({1'b0,g}));state<=7;end
    7:begin
     // /65536 envelope, /128 velocity, /8 headroom, /8 volume. Organ's
     // harmonic sum <2 is compensated once, never summed as extra voices.
     sum<=next_sum;
     if(idx==31)begin
      if((output_gain>>>(organ_q?4:3))>32767)pcm<=16'sh7fff;
      else if((output_gain>>>(organ_q?4:3))< -32768)pcm<=16'sh8000;
      else pcm<=output_gain>>>(organ_q?4:3);
      valid<=1;state<=0;
     end else begin idx<=idx+1'b1;state<=8;end
    end
   8:state<=1;
   endcase
  end
 end
endmodule
