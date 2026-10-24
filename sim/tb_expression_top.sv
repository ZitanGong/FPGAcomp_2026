`timescale 1ns/1ps
module tb_expression_top;
GSR GSR(.GSRI(1'b1));
tri1 [2:0] scl,sda;reg rx=1;
reg [209:0] points=0;reg [79:0] velocities={10{8'd128}};reg update=0;
reg [20:0] keyboard=0;
top #(.TOUCH_PATCH(1),.TOUCH_AUDIO(1)) dut(.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
 .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(rx),.hdmi_clk(1'b0));
integer audio=0,sounding=0,rises=0,checks=0,pf;reg old_gate=0;
reg [31:0] phase_before,step_before,held_other,first_pitch;
always @(posedge dut.clk)begin
 if(!dut.rst && dut.ce && dut.expression_active_q)begin
  phase_before=dut.u_core.u_synth.V[0].u_voice.phase;
  step_before=dut.timbre==1 ? dut.u_core.u_synth.V[0].u_voice.organ_fcw_q : dut.u_core.u_synth.fcw[0];
  #1;
  if(dut.u_core.u_synth.V[0].u_voice.phase!==phase_before+step_before)$fatal(1,"legato oscillator phase reset or wrong increment");
  checks=checks+1;
 end
end
always @(negedge dut.clk)begin
 if(!dut.rst)begin
  for(pf=0;pf<21;pf=pf+1)
   if(dut.u_core.u_synth.piano_fcw[pf*32+:32]!==dut.base_fcw[pf])$fatal(1,"fixed piano pitch changed key=%0d",pf);
  if(dut.engine_gate[0] && !old_gate)rises=rises+1;
  old_gate=dut.engine_gate[0];
  if(dut.valid)begin audio=audio+1;if(dut.pcm!=0)sounding=sounding+1;end
 end
end
task frames(input integer n);repeat(n)begin @(posedge dut.ce);@(negedge dut.ce);end endtask
task commit;begin @(negedge dut.clk);update=1;@(negedge dut.clk);update=0;repeat(60)@(negedge dut.clk);end endtask
function [7:0] crc8(input [7:0] c,input [7:0] b);
 integer k;begin crc8=c^b;for(k=0;k<8;k=k+1)crc8=crc8[7] ? (crc8<<1)^8'h07 : crc8<<1;end
endfunction
task byte_tx(input [7:0] b);
 integer k;begin rx=0;#8680.55;for(k=0;k<8;k=k+1)begin rx=b[k];#8680.55;end rx=1;#8680.55;end
endtask
task command(input [7:0] cmd,input integer len,input [23:0] data);
 integer k;reg [7:0] c,b;
 begin c=crc8(crc8(0,cmd),len);byte_tx(8'ha5);byte_tx(cmd);byte_tx(len);
 for(k=0;k<len;k=k+1)begin b=data>>(8*k);c=crc8(c,b);byte_tx(b);end
 byte_tx(c);repeat(10)@(negedge dut.clk);end
endtask
initial begin
 force dut.display_points=points;force dut.patch_track_velocity=velocities;force dut.patch_done=update;
 force dut.patch_notes=keyboard;force dut.patch_velocity={21{8'd128}};
 $readmemh("rom/song_little_star.hex",dut.u_song0.mem);$readmemh("rom/song_normal_no_more.hex",dut.u_song1.mem);
 wait(!dut.rst);frames(3);
 if(dut.expression_enabled || dut.timbre!=3)$fatal(1,"power-up keyboard/piano changed");
 command(8'h0f,1,1);frames(3);
 if(!dut.expression_active_q || dut.timbre!=1)$fatal(1,"UART did not enable organ expression");
 points[9*21 +: 21]={1'b1,10'd219,10'd250};velocities[9*8 +: 8]=64;commit();frames(12);
 first_pitch=dut.u_core.u_synth.fcw[0];
 if(dut.engine_gate!==1 || first_pitch<24000000 || first_pitch>25000000)$fatal(1,"initial voice/FCW failed");
 points[8*21 +: 21]={1'b1,10'd73,10'd80};commit();frames(4);held_other=dut.u_core.u_synth.fcw[1];
 points[9*21 +: 21]={1'b1,10'd365,10'd250};commit();frames(40);
 if(dut.engine_gate!==3 || dut.u_core.u_synth.fcw[0]<=first_pitch || dut.u_core.u_synth.fcw[1]!==held_other || rises!=1)$fatal(1,"slide retuned another finger or retriggered");
 points[0*21 +: 21]={1'b1,10'd512,10'd420};points[1*21 +: 21]={1'b1,10'd804,10'd420};commit();frames(4);
 if(dut.engine_gate!==15)$fatal(1,"four-way polyphony failed");
 if(sounding<20 || dut.fault)$fatal(1,"silent/faulting expression audio");
 command(8'h01,1,0);frames(4);
 if(!dut.expression_active_q || dut.engine_gate!==15)$fatal(1,"sine expression unavailable");
 $display("PROGRESS expression audio=%0d phase_checks=%0d",audio,checks);$fflush();
 command(8'h0e,3,24'h000800);frames(4);
 if(dut.expression_active_q || dut.engine_gate!==21'h800 || dut.u_core.u_synth.fcw[0]!==dut.base_fcw[0])$fatal(1,"remote takeover/restored FCW failed");
 command(8'h05,0,0);frames(3);commit();frames(4);
 if(!dut.expression_active_q || dut.engine_gate!==15)$fatal(1,"STOP did not restore continuous touch");
 command(8'h01,1,3);keyboard=21'd1<<7;frames(4);
 if(dut.expression_active_q || dut.engine_gate!==21'h800)$fatal(1,"piano did not retain fixed keyboard mode");
 keyboard=0;frames(4);keyboard=21'h78;frames(64);
 if(dut.engine_gate!==15 || dut.fault)$fatal(1,"first four piano voices failed after expression");
 keyboard=0;frames(4);
 command(8'h0f,1,0);frames(4);
 if(dut.expression_enabled)$fatal(1,"disable mode failed");
 // Exercise chord routing using real debouncer outputs; no one-second wait.
 force dut.key1_held=1;force dut.key2_held=1;force dut.key1_long=1;
 @(negedge dut.clk);force dut.key1_long=0;repeat(3)@(negedge dut.clk);
 force dut.key2_long=1;@(negedge dut.clk);force dut.key2_long=0;
 if(!dut.expression_enabled)$fatal(1,"chord toggled twice");
 force dut.key1_held=0;force dut.key2_held=0;force dut.key1_short=1;force dut.key2_short=1;
 @(negedge dut.clk);force dut.key1_short=0;force dut.key2_short=0;
 repeat(5)@(negedge dut.clk);if(dut.volume!==5)$fatal(1,"chord release changed volume");
 $display("PASS expression top: UART mode, real audio and phase continuity, four independent pitches, source takeover/restoration, piano fallback, button chord; %0d PCM frames",audio);$finish;
end
initial begin #30000000;$fatal(1,"integration timeout");end
endmodule
