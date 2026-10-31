`timescale 1ns/1ps
module tb_ten_touch;
 GSR GSR(.GSRI(1'b1));
 reg refclk=0;always #10 refclk=~refclk;
 tri1[2:0]scl,sda;
 reg[209:0]points=0;reg update=0;
 top_natural35_board dut(.hdmi_clk(refclk),.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
 .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(1'b1));
 integer t,i,f;
 task frame;begin @(posedge dut.u_top.ce);@(negedge dut.u_top.ce);end endtask
 task publish;begin
 @(negedge dut.u_top.clk);update=1;@(negedge dut.u_top.clk);update=0;
 repeat(4)frame();
 end endtask
 initial begin
 // Park display clocks for audio/control regression; separate raster test covers HDMI.
 force dut.u_top.u_scope.pixel_clk=1'b0;force dut.u_top.u_scope.pixel_clk_5x=1'b0;
 force dut.u_top.expression_enabled=1'b1;
 force dut.u_top.layout_points=points;force dut.u_top.layout_done=update;
 force dut.u_top.layout_velocity={10{8'd128}};
 wait(dut.u_top.audio_pll_lock);wait(!dut.u_top.rst);
 for(t=0;t<4;t=t+1)begin
 case(t)
 0:force dut.u_top.timbre=0;1:force dut.u_top.timbre=1;
 2:force dut.u_top.timbre=2;3:force dut.u_top.timbre=3;
 endcase
 repeat(3)frame();
 for(i=0;i<10;i=i+1)points[i*21+:21]={1'b1,10'(73+(i%7)*146),10'(518-(i/7)*116)};
 publish();
 if(dut.u_top.expression_gate!==10'h3ff || dut.u_top.u_core.gates[9:0]!==10'h3ff)
 $fatal(1,"ten touches not routed timbre %0d mapper=%h core=%h",t,dut.u_top.expression_gate,dut.u_top.u_core.gates[9:0]);
 for(f=0;f<12;f=f+1)begin
 for(i=0;i<10;i=i+1)points[i*21+10+:10]=73+(i%7)*146+f;
 publish();
 if(dut.u_top.expression_gate!==10'h3ff)$fatal(1,"voice stolen");
 if(dut.u_top.gesture_overrun || dut.u_top.fault)$fatal(1,"audio/gesture overrun");
 end
 end
 points=0;publish();repeat(130)frame();publish();
 if(dut.u_top.expression_gate!==0)$fatal(1,"release stuck");
 $display("PASS ten touch: all four timbres, ten simultaneous gates, independent movement, release, no overrun");$finish;
 end
 initial begin #10000000;$fatal(1,"timeout");end
endmodule
