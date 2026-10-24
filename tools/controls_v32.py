def apply(root):
 def edit(n,pairs):
  p=root/n;s=p.read_text(encoding='utf-8')
  for a,b in pairs:
   assert s.count(a)==1,(n,a[:65],s.count(a));s=s.replace(a,b)
  p.write_text(s,encoding='utf-8')
 edit('src/natural35/natural35_voice.v',[
  ('parameter FILE =', 'parameter OUTER_ADSR=0,parameter EXTERNAL_BEND=0,\n    parameter FILE ='),
  ('input signed [15:0] pitch_bend,','input signed [15:0] pitch_bend, input physical_adsr,'),
  ('wire [31:0] fcw_eff=(timbre<2) ?', 'wire [31:0] fcw_eff=(!EXTERNAL_BEND && timbre<2) ?'),
  ("wire [32:0] tracked_amp = (timbre==2'd2) ? KS_TRACKED_AMP :\n                             (timbre==2'd3) ? PIANO_TRACKED_AMP : envelope_amp;",'''wire use_outer=OUTER_ADSR && physical_adsr;
    wire[15:0]gain_sel=timbre==2 ? KS_NOTE_GAIN : NOTE_GAIN;
    wire[15:0]env_sel=(timbre<2 || use_outer) ? adsr_env : 16'hffff;
    wire[32:0]tracked_amp={1'b0,env_sel}*gain_sel+33'd16384;
    reg[32:0]amp_wide;'''),
  ('phase<=0; amp<=0; body_delay<=0;','phase<=0; amp<=0; amp_wide<=0;body_delay<=0;'),
  ('amp <= tracked_amp[30:15];','amp_wide <= tracked_amp;'),
  ('if (v[1]) begin\n                body_delay', 'if (v[1]) begin\n                amp<=amp_wide[30:15];\n                body_delay')])
 edit('src/natural35/natural35_synth.v',[
  ('parameter FILE =','parameter OUTER_ADSR=0,\n    parameter FILE ='),
  ('input signed [15:0] pitch_bend,','input signed [15:0] pitch_bend,input physical_adsr,'),
  ('wire [559:0] voices;', '''wire [559:0] voices;
    wire[1215:0]tuned;wire bend_busy;
    generate if(FCW_WRITABLE==0)begin: SHARED_BEND
      natural38_bend_bank bend_bank(clk,rst,ce,pitch_bend,tuned,bend_busy);
    end else begin assign tuned=0;assign bend_busy=0;end endgenerate'''),
  ('natural35_voice #(.FILE(FILE)', 'natural35_voice #(.OUTER_ADSR(OUTER_ADSR),.EXTERNAL_BEND(FCW_WRITABLE==0),.FILE(FILE)'),
  ('.timbre(timbre),.pitch_bend(pitch_bend),\n            .fcw(fcw[g])', '.timbre(timbre),.pitch_bend(FCW_WRITABLE==0?16\'sd0:pitch_bend),.physical_adsr(physical_adsr),\n            .fcw(FCW_WRITABLE==0?tuned[g*32+:32]:fcw[g])'),
  ('natural35_extra_synth #(.EXTERNAL_PIANO(1)', 'natural35_extra_synth #(.OUTER_ADSR(OUTER_ADSR),.EXTERNAL_BEND(FCW_WRITABLE==0),.EXTERNAL_PIANO(1)'),
  ('.external_piano(piano_pcm[35*16+:48])', '.physical_adsr(physical_adsr),.tuned_fcw(tuned[35*32+:96]),.external_piano(piano_pcm[35*16+:48])')])
 edit('src/natural35/natural35_extra_synth.v',[
  ('parameter FILE =','parameter OUTER_ADSR=0,parameter EXTERNAL_BEND=0,\n    parameter FILE ='),
  ('input signed [15:0] pitch_bend,','input signed [15:0] pitch_bend,input physical_adsr,input[95:0]tuned_fcw,'),
  ('natural35_voice #(.FILE(FILE)','natural35_voice #(.OUTER_ADSR(OUTER_ADSR),.EXTERNAL_BEND(EXTERNAL_BEND),.FILE(FILE)'),
  ('.timbre(timbre),.pitch_bend(pitch_bend),\n            .fcw(fcw[g])', '.timbre(timbre),.pitch_bend(EXTERNAL_BEND?16\'sd0:pitch_bend),.physical_adsr(physical_adsr),\n            .fcw(EXTERNAL_BEND?tuned_fcw[g*32+:32]:fcw[g])')])
 edit('src/natural35/natural35_audio_core.v',[
  ('if(demo_enable && timbre<2)begin','if(demo_enable)begin'),
  ('natural35_synth #(.EXTRA_EN(1)','natural35_synth #(.OUTER_ADSR(1),.EXTRA_EN(1)'),
  ('.pitch_bend(pitch_bend),','.physical_adsr(demo_enable),.pitch_bend(pitch_bend),')])
 edit('src/natural35/natural35_ble_link.v',[("tele_active,6'd0,tele_layout,8'd4};","tele_active,6'd0,tele_layout,8'd5};")])
 p=root/'build_natural35.tcl'
 p.write_text(p.read_text().replace('add_file src/natural35/natural38_bend_bank.v\n',''))
 edit('build_natural35.tcl',[('synth_natural35_v31','synth_natural35_v32'),('add_file src/audio_core.v','add_file src/natural35/natural38_bend_bank.v\nadd_file src/audio_core.v')])
if __name__=='__main__':
 from pathlib import Path
 apply(Path(__file__).resolve().parents[1])
