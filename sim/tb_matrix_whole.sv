`timescale 1ns/1ps
module tb_matrix_whole;
 GSR GSR(.GSRI(1'b1));tri1[2:0]scl,sda;reg rx=1;
 reg[209:0]points=0;reg update=0;integer frames_seen=0;
 top #(.TOUCH_PATCH(1),.TOUCH_AUDIO(1),.MATRIX32(1)) dut(.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
  .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(rx),.hdmi_clk(1'b0));
 always @(negedge dut.clk)if(!dut.rst && dut.valid)frames_seen=frames_seen+1;
 function[7:0]crc8(input[7:0]c,input[7:0]b);integer k;begin
  crc8=c^b;for(k=0;k<8;k=k+1)crc8=crc8[7]?(crc8<<1)^8'h07:crc8<<1;end endfunction
 task byte_tx(input[7:0]b);integer k;begin rx=0;#8680.55;
 for(k=0;k<8;k=k+1)begin rx=b[k];#8680.55;end rx=1;#8680.55;end endtask
 task command(input[7:0]cmd,input integer len,input[39:0]data);integer k;reg[7:0]crc,b;begin
  crc=crc8(crc8(0,cmd),len);byte_tx(8'ha5);byte_tx(cmd);byte_tx(len);
  for(k=0;k<len;k=k+1)begin b=data>>(k*8);crc=crc8(crc,b);byte_tx(b);end byte_tx(crc);
  repeat(20)@(negedge dut.clk);
 end endtask
 task frames(input integer n);repeat(n)begin @(posedge dut.ce);@(negedge dut.ce);end endtask
 task commit;begin @(negedge dut.clk);update=1;@(negedge dut.clk);update=0;repeat(60)@(negedge dut.clk);end endtask
 reg[31:0]pitch,held;
 initial begin
  force dut.display_points=points;force dut.patch_track_velocity={10{8'd128}};force dut.patch_done=update;
  $readmemh("rom/song_little_star.hex",dut.u_song0.mem);$readmemh("rom/song_normal_no_more.hex",dut.u_song1.mem);
  wait(!dut.rst);frames(3);command(8'h20,1,1);frames(3);
  if(!dut.matrix_active || dut.timbre!=1)$fatal(1,"matrix did not select supported organ");
  command(8'h21,5,40'h07ffffffff);frames(5);
  if(dut.matrix_gate!==32'hffffffff || dut.matrix_waiting!=3 || dut.matrix_voices!=32)$fatal(1,"actual UART did not produce 32 voices");
  if(dut.matrix_display!==35'h0ffffffff)$fatal(1,"telemetry highlights requested rather than allocated keys");
  command(8'h20,1,2);frames(3);
  command(8'h21,5,40'h0100000000);frames(2);
  if(dut.matrix_remote!==0)$fatal(1,"32-key layout accepted nonexistent key 33");
  command(8'h21,5,40'h0000000001);frames(3);
  if(dut.matrix_alloc_gate==0)$fatal(1,"4x8 remote note failed");
  command(8'h21,5,0);frames(3);command(8'h0f,1,1);frames(3);
  points[0+:21]={1'b1,10'd64,10'd50};commit();frames(6);pitch=dut.expression_target[31:0];
  if(dut.matrix_gate[0]!==1)$fatal(1,"matrix expression did not sound");
  points[0+:21]={1'b1,10'd66,10'd50};commit();frames(3);
  if(dut.expression_target[31:0]!==pitch)$fatal(1,"tiny stationary jitter changed pitch");
  points[0+:21]={1'b1,10'd64,10'd400};commit();frames(10);
  if(dut.expression_target[31:0]<pitch*2 || dut.expression_target[31:0]>pitch*3)$fatal(1,"vertical row movement not sixteen semitones old=%0d new=%0d",pitch,dut.expression_target[31:0]);
  held=dut.expression_target[31:0];points[0+:21]={1'b1,10'd130,10'd400};commit();frames(8);
  if(dut.expression_target[31:0]<=held)$fatal(1,"horizontal slide stopped working");
  command(8'h20,1,0);frames(3);
  if(dut.matrix_active)$fatal(1,"legacy mode unavailable");
  command(8'h01,1,3);frames(3);
  if(dut.timbre!=3 || dut.matrix_active || dut.fault)$fatal(1,"legacy piano/transport fault");
  $display("PASS whole matrix: real UART 5x7/4x8, 32 active voices, overflow, actual-key telemetry, mode/timbre fallback, deadband and horizontal/vertical slide, no audio transport fault; %0d frames",frames_seen);$finish;
 end
 initial begin #40000000;$fatal(1,"whole matrix timeout");end
endmodule
