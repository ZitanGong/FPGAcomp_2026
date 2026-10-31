`timescale 1ns/1ps
module tb_ten_semitones;
 GSR GSR(.GSRI(1'b1));reg clk=0,rst=1,ce=0;always #5 clk=~clk;
 reg[1:0]timbre=2;reg[34:0]keys=0;reg[59:0]chromatic=0;
 wire valid,clip;wire signed[15:0]pcm;reg[81:0]params_rom[0:63];
 integer ks_starts[0:9],piano_starts[0:9],energy[0:9];integer i,j,t,n,group;
 natural35_synth #(.EXPR_VOICES(10),.EXPRESSION(1),.NOTE_TUNING(1),.FCW_WRITABLE(0),.PIANO_FIXED_FCW(1),.SHIFT(6),.GAIN(1)) dut(
  .clk(clk),.rst(rst),.ce(ce),.keys(keys),.timbre(timbre),.volume(3'd7),.pitch_bend(16'sd0),.physical_adsr(1'b0),
  .cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),.a_n(16'd1),.d_n(16'd1),.s_lv(16'd32768),.r_n(16'd1),
  .pcm(pcm),.valid(valid),.clip(clip),.extra_gate(3'd0),.key_vel({35{8'd128}}),
  .expression_active(1'b1),.expression_fcw(320'd0),.expression_notes(60'd0),.expression_chromatic(chromatic),.note_offsets(315'd0),.note_revision(16'd0));
 genvar g;generate for(g=0;g<10;g=g+1)begin: CHECK
  always @(posedge clk)if(!rst)begin
   if(dut.V[g].u_voice.ks_tick && dut.V[g].u_voice.ks_timbre && dut.V[g].u_voice.ks_trigger)ks_starts[g]=ks_starts[g]+1;
   if(dut.u_piano_bank.ENG[g/6].ephase==2 && dut.u_piano_bank.ENG[g/6].state==1 && dut.u_piano_bank.ENG[g/6].index==0 &&
      dut.u_piano_bank.ENG[g/6].slot==g%6 && dut.u_piano_bank.ENG[g/6].trigger)piano_starts[g]=piano_starts[g]+1;
   if(ce && keys[g] && dut.V[g].voice_fcw!==params_rom[chromatic[g*6+:6]][81:50])$fatal(1,"semitone FCW mismatch voice=%0d",g);
  end
 end endgenerate
 task frame;begin
  ce=1;@(negedge clk);ce=0;repeat(1023)@(negedge clk);
  for(j=0;j<10;j=j+1)energy[j]=energy[j]+($signed(dut.voices[j*16+:16])<0?-$signed(dut.voices[j*16+:16]):$signed(dut.voices[j*16+:16]));
  if(clip)$fatal(1,"audio deadline/clip fault");
 end endtask
 initial begin
  $readmemh("rom/expression_physical.hex",params_rom);
  for(i=0;i<10;i=i+1)begin ks_starts[i]=0;piano_starts[i]=0;energy[i]=0;end
  repeat(5)@(negedge clk);rst=0;repeat(5)@(negedge clk);
  for(t=2;t<=3;t=t+1)begin
   timbre=t;
   for(group=0;group<6;group=group+1)begin
    for(i=0;i<10;i=i+1)begin chromatic[i*6+:6]=group*10+i;energy[i]=0;end
    repeat(5)@(negedge clk);keys=35'h3ff;repeat(64)frame();
    for(i=0;i<10;i=i+1)begin
     if(energy[i]==0)$fatal(1,"silent timbre=%0d semitone=%0d voice=%0d",t,group*10+i,i);
     if(t==2 && ks_starts[i]!=group+1)$fatal(1,"pluck retrigger count voice=%0d actual=%0d",i,ks_starts[i]);
     if(t==3 && piano_starts[i]!=group+1)$fatal(1,"piano retrigger count voice=%0d actual=%0d",i,piano_starts[i]);
    end
   end
   keys=0;repeat(2)frame();
  end
  $display("PASS ten semitones: 60 equal-tempered pitches C2-B6, both physical timbres, ten sounding voices, one retrigger per step and sparams_rom held gates");$finish;
 end
 initial begin #15000000;$fatal(1,"physical semitone timeout");end
endmodule
