`timescale 1ns/1ps
module tb_expression_engine;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=1,ce=0;always #5 clk=~clk;
 reg expression=1;reg[1:0]timbre=1;reg[34:0]keys=0;
 reg[127:0]pitch=0;reg[23:0]notes=0;
 reg[15:0]a=8,d=12,s=16384,r=10;
 reg[63:0]cfg=0;
 wire signed[15:0]pcm;wire valid,clip;
 natural35_synth #(.EXPRESSION(1),.FCW_WRITABLE(0),.PIANO_FIXED_FCW(1),.OUTER_ADSR(1),.VEL_EN(1),.SHIFT(6),.GAIN(3)) dut(
  .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(3'd7),
  .pitch_bend(16'sd0),.physical_adsr(1'b1),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
  .a_n(a),.d_n(d),.s_lv(s),.r_n(r),.pcm(pcm),.valid(valid),.clip(clip),
  .extra_gate(3'd0),.key_vel({35{8'd128}}),.recent_activity(),
  .expression_active(expression),.expression_fcw(pitch),.expression_notes(notes));
 always @(posedge clk)if(rst)cfg<=0;else if(ce)cfg<={a,d,s,r};
 function[15:0]gain(input[5:0]n);begin case(n)
  14:gain=18022;15:gain=17564;16:gain=17105;17:gain=16646;
  18:gain=16187;19:gain=15729;20:gain=15073;
  21,28:gain=13435;22,29:gain=12911;23,30:gain=12386;
  24,31:gain=11862;25,32:gain=11338;26,33:gain=10813;27,34:gain=10158;
  default:gain=32768;endcase end endfunction
 wire[559:0]num,den,quo,rem;wire[34:0]req;wire div_over;
 natural35_divbank refdiv(clk,dut.synth_rst,req,num,den,quo,rem,div_over,ce);
 assign req[34:4]=0;assign num[559:64]=0;assign den[559:64]=0;
 wire[63:0]ref_pcm;wire[3:0]ref_valid;
 genvar g;
 generate for(g=0;g<4;g=g+1)begin: REF
  // Independent original waveform ROM and ADSR; no simplified synth model.
  natural35_voice #(.EXPRESSION_GAIN(1),.ENV_CFG_REGISTERED(1),.EXTERNAL_BEND(1),.OUTER_ADSR(1)) voice(
   .clk(clk),.rst(dut.synth_rst),.ce(ce),.gate(keys[g]),.timbre(timbre),
   .pitch_bend(16'sd0),.physical_adsr(1'b1),.fcw(pitch[g*32+:32]),.piano_in(16'sd0),
   .a_n(cfg[63:48]),.d_n(cfg[47:32]),.s_lv(cfg[31:16]),.r_n(cfg[15:0]),
   .pcm(ref_pcm[g*16+:16]),.valid(ref_valid[g]),.div_request(req[g]),
   .div_num(num[g*16+:16]),.div_den(den[g*16+:16]),.div_quo(quo[g*16+:16]),.div_rem(rem[g*16+:16]),
   .wave_en(),.wave_addr(),.wave_in(16'sd0),.expression_active(1'b1),.expression_gain(gain(notes[g*6+:6])));
 end endgenerate
 integer checks=0,heard=0;
 always @(negedge clk)if(!dut.synth_rst && expression)begin
  if(dut.voices[63:0]!==ref_pcm || dut.vv[3:0]!==ref_valid)
   $fatal(1,"continuous engine differs from existing voices: frame=%0d actual=%h reference=%h",checks,dut.voices[63:0],ref_pcm);
  if(ref_valid[0])begin checks=checks+1;if(ref_pcm!=0)heard=heard+1;end
  if(div_over || clip)$fatal(1,"audio fault");
 end
 task frame;begin ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);end endtask
 integer t,n,k;reg[31:0]fcws[0:34];
 initial begin
  $readmemh("rom/natural35_fcw.hex",fcws);
  repeat(5)@(negedge clk);rst=0;repeat(3)@(negedge clk);
  for(t=0;t<2;t=t+1)begin
   timbre=t;
   for(n=0;n<35;n=n+4)begin
    for(k=0;k<4;k=k+1)begin
     notes[k*6+:6]=(n+k)%35;pitch[k*32+:32]=fcws[(n+k)%35];
    end
    keys=15;repeat(26)frame();
    if(dut.V[0].u_voice.adsr_env!=s)$fatal(1,"sustain setting ignored");
    // A legato pitch move must leave the envelope in sustain.
    pitch[31:0]=pitch[31:0]+(pitch[31:0]>>4);repeat(4)frame();
    if(dut.V[0].u_voice.adsr_env!=s)$fatal(1,"glide retriggered envelope");
    keys=0;repeat(13)frame();
    if(dut.V[0].u_voice.adsr_env!=0)$fatal(1,"release setting ignored");
   end
  end
  keys=1;repeat(2)frame();
  @(negedge clk);expression=0;repeat(2)@(negedge clk);
  if(dut.V[0].u_voice.adsr_env!=0)$fatal(1,"source switch retained releasing expression voice");
  if(checks<700 || heard<500)$fatal(1,"insufficient sounding coverage");
  $display("PASS expression engine: %0d frames, four voices, all35 note gains, sine/organ, ADSR and legato, source handoff",checks);
  $finish;
 end
 initial begin #10000000;$fatal(1,"timeout");end
endmodule
