`timescale 1ns/1ps
module tb_natural35_whole;
GSR GSR(.GSRI(1'b1));tri1[2:0]scl,sda;reg rx=1;
reg[209:0]points=0;reg update=0;integer count=0,t;
top_natural35 #(.TOUCH_PATCH(1),.TOUCH_AUDIO(1),.MATRIX32(1)) dut(.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),.touch_scl(scl),.touch_sda(sda),.uart_rx_pin(rx),.hdmi_clk(1'b0));
function[7:0]crc8(input[7:0]c,input[7:0]b);integer k;begin crc8=c^b;for(k=0;k<8;k=k+1)crc8=crc8[7]?(crc8<<1)^8'h07:crc8<<1;end endfunction
task byte_tx(input[7:0]b);integer k;begin rx=0;#8680.55;for(k=0;k<8;k=k+1)begin rx=b[k];#8680.55;end rx=1;#8680.55;end endtask
task command(input[7:0]cmd,input integer len,input[39:0]data);integer k;reg[7:0]crc,b;begin
crc=crc8(crc8(0,cmd),len);byte_tx(8'ha5);byte_tx(cmd);byte_tx(len);for(k=0;k<len;k=k+1)begin b=data>>(k*8);crc=crc8(crc,b);byte_tx(b);end byte_tx(crc);repeat(30)@(negedge dut.clk);end endtask
task frames(input integer n);repeat(n)begin @(posedge dut.ce);@(negedge dut.ce);end endtask
task commit;begin @(negedge dut.clk);update=1;@(negedge dut.clk);update=0;repeat(500)@(negedge dut.clk);end endtask
always @(negedge dut.clk)if(!dut.rst && dut.valid)begin count=count+1;if(^dut.pcm===1'bx)$fatal(1,"unknown DAC sample");end
reg[31:0]p,sharp,octave[0:2047];
wire rb,rw,rs,rc,ru,ro,eb,ew,es,em,ec,eu,eo;
pt8211_tx reference_dac(dut.clk,dut.rst,dut.dry_pcm,dut.dry_valid,rb,rw,rs,rc,ru,ro);
i2s_tx reference_ext(dut.clk,dut.rst,dut.dry_pcm,dut.dry_valid,ec,eb,ew,es,em,eu,eo);
integer dry_count=0,fx_count=0,fx_age=0,frame_age=0,max_fx_age=0;
reg signed[15:0]expected_pcm;
always @(negedge dut.clk)if(!dut.rst)begin
 if(dut.ce)frame_age=0;else frame_age=frame_age+1;
 if(dut.dry_valid)begin expected_pcm=dut.dry_pcm;dry_count=dry_count+1;fx_age=0;end
 else fx_age=fx_age+1;
 if(dut.valid)begin
  fx_count=fx_count+1;
  if(dut.pcm!==expected_pcm)$fatal(1,"FX bypass sample mismatch");
  if(fx_age!=17)$fatal(1,"FX connection latency %0d",fx_age);
  if(frame_age>=56)$fatal(1,"FX missed external DAC deadline");
  if(frame_age>max_fx_age)max_fx_age=frame_age;
 end
 if({rb,rw,rs}!=={dut.hp_bclk,dut.hp_ws,dut.hp_sd})$fatal(1,"onboard DAC frame changed");
 if({eb,ew,es,em}!=={dut.ext_i2s_bclk,dut.ext_i2s_lrck,dut.ext_i2s_din,dut.ext_i2s_mclk})$fatal(1,"external DAC frame changed");
 if(dut.u_fx.overrun || dut.u_room.overrun)$fatal(1,"FX overrun");
end
initial begin
force dut.display_points=points;force dut.patch_track_velocity={10{8'd128}};force dut.patch_done=update;
$readmemh("rom/song_little_star.hex",dut.u_song0.mem);
$readmemh("rom/expression_octave_v19.hex",octave);
wait(!dut.rst);frames(3);
if(dut.matrix_layout!=1)$fatal(1,"boot layout must be5x7");
command(8'h02,1,2);
command(8'h20,1,2);if(dut.matrix_layout!=2)$fatal(1,"4x7 not accepted");
command(8'h20,1,3);if(dut.matrix_layout!=3)$fatal(1,"3x7 not accepted");
command(8'h20,1,0);if(dut.matrix_layout!=3)$fatal(1,"invalid layout accepted");
command(8'h20,1,1);
for(t=0;t<4;t=t+1)begin
 command(8'h01,1,t);command(8'h21,5,40'h07ffffffff);frames(5);
 if(dut.timbre!=t || dut.matrix_requests!=35'h7ffffffff || dut.matrix_voices!=35)$fatal(1,"all35 unavailable for timbre %0d",t);
 if(dut.u_core.u_synth.div_overrun)$fatal(1,"shared envelope overrun");
 command(8'h21,5,0);frames(2);
end
for(t=2;t<=3;t=t+1)begin
 command(8'h20,1,t);command(8'h21,5,40'h0400000080);frames(3);
 if(dut.matrix_requests!=35'h400000080)$fatal(1,"remote range clipped in layout %0d",t);
 command(8'h21,5,0);
end
command(8'h20,1,1);
command(8'h01,1,1);command(8'h0f,1,1);frames(3);
// Apply ADSR through the real UART while continuous pitch is enabled.
command(8'h24,2,8);command(8'h25,2,12);command(8'h26,2,16384);command(8'h27,2,10);
command(8'h22,1,1);
points[0+:21]={1'b1,10'd73,10'd287};commit();frames(4);p=dut.expression_target[31:0];
frames(30);
if(dut.u_core.u_synth.V[0].u_voice.adsr_env!==16'd16384)$fatal(1,"continuous organ ignored BLE ADSR sustain");
points[0+:21]={1'b1,10'd73,10'd403};commit();frames(4);
if(dut.expression_target[31:0]!==p || dut.expression_gate!==1)$fatal(1,"vertical movement changed onset octave/gate");
points[0+:21]={1'b1,10'd73,10'd0};commit();frames(4);
if(dut.expression_target[31:0]!==p || dut.expression_gate!==1)$fatal(1,"vertical edge changed onset octave/gate");
points[0+:21]={1'b1,10'd146,10'd575};repeat(16)commit();frames(4);
sharp=(octave[128]>>1)<<2;
if(dut.expression_target[31:0]!==sharp || dut.expression_gate!==1)$fatal(1,"horizontal C-to-D glide missed C-sharp target");
if(dut.expression_target[31:0]<=p)$fatal(1,"horizontal glide did not raise pitch");
if(dut.u_core.u_synth.V[0].u_voice.adsr_env!==16'd16384)$fatal(1,"continuous glide retriggered ADSR");
points=0;commit();frames(145); // Existing mapper bridges 128 audio frames of contact loss.
if(dut.u_core.u_synth.V[0].u_voice.adsr_env!==0)$fatal(1,"continuous organ ignored BLE ADSR release");
command(8'h22,1,0);
// Scheduler event timing is checked separately against all1223 ROM records.
// Here force its published gates to verify the actual song-to-DAC routing.
points=0;commit();command(8'h06,1,1);command(8'h03,0,0);
// Force the source register; ModelSim folds bits of its output-net alias.
force dut.u_song1.gate={3'b111,35'd1};
for(t=0;t<4;t=t+1)begin
 command(8'h01,1,t);frames(24);
 if(!dut.auto_mode || dut.matrix_requests!=1 || dut.u_core.extra_gate!=7)$fatal(1,"score route timbre%0d",t);
 if(dut.matrix_expression_active)$fatal(1,"score incorrectly used continuous engine");
end
command(8'h04,0,0);frames(3);
if(dut.u_core.extra_gate!=0 || dut.matrix_requests!=0)$fatal(1,"pause left score gates on");
command(8'h05,0,0);frames(3);release dut.u_song1.gate;
if(dut.u_core.extra_gate!=0)$fatal(1,"stop left extra voice on");
if(dut.fault)$fatal(1,"audio fault");
if(fx_count<1000 || dry_count-fx_count>1)$fatal(1,"FX dropped samples");
$display("PASS FX integrated bypass: samples=%0d latest_valid_after_CE=%0d, both DAC serial streams exact",fx_count,max_fx_age);
$display("PASS natural35 whole: UART four timbres,35 gates,3/4/5x7,locked onset octave,horizontal C-sharp glide,3 extra score voices,pause/stop,valid DAC samples; frames=%0d",count);$finish;
end
initial begin #40000000;$fatal(1,"timeout");end
endmodule
