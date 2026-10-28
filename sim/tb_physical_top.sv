`timescale 1ns/1ps
module tb_physical_top;
 GSR GSR(.GSRI(1'b1));
 reg refclk=0;always #10 refclk=~refclk;
 tri1[2:0]scl,sda;
 reg[209:0]points=0;reg update=0;
 top_natural35_board dut(.hdmi_clk(refclk),.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
  .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(1'b1));
 reg[81:0]params[0:63];integer t;
 task frame;begin @(posedge dut.u_top.ce);@(negedge dut.u_top.ce);end endtask
 task point_update;input[9:0]x;begin
  @(negedge dut.u_top.clk);points[20:0]={1'b1,x,10'd518};update=1;
  @(negedge dut.u_top.clk);update=0;repeat(3)frame();
 end endtask
 initial begin
  $readmemh("rom/expression_physical.hex",params);
  force dut.u_top.expression_enabled=1'b1;
  force dut.u_top.layout_points=points;force dut.u_top.layout_done=update;
  force dut.u_top.layout_velocity={10{8'd128}};
  wait(dut.u_top.audio_pll_lock);wait(!dut.u_top.rst);
  for(t=2;t<4;t=t+1)begin
   if(t==2)force dut.u_top.timbre=2'd2;else force dut.u_top.timbre=2'd3;
   repeat(3)frame();point_update(10'd73);
   if(!dut.u_top.matrix_expression_active || !dut.u_top.u_core.gates[0])$fatal(1,"physical expression not routed");
   point_update(10'd219);
   if(dut.u_top.expression_chromatic[5:0]!=2)$fatal(1,"top half-tone target");
   if(t==2 && dut.u_top.u_core.u_synth.V[0].u_voice.dynamic_delay!==params[2][49:40])$fatal(1,"top pluck retune");
   if(t==3 && dut.u_top.u_core.u_synth.piano_fcw[31:0]!==params[2][81:50])$fatal(1,"top piano retune");
  end
  $display("PASS physical board top: PLL/reset, touch ownership, pluck and piano stepped routing");$finish;
 end
 initial begin #5000000;$fatal(1,"top timeout");end
endmodule
