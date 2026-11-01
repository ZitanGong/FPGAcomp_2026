`timescale 1ns/1ps
module tb_menu_board;
GSR GSR(.GSRI(1'b1));reg refclk=0;always #10 refclk=~refclk;tri1[2:0]scl,sda;
reg[209:0]points=0;reg update=0;
reg[1:0]led_layout=1;integer l;
top_natural35_board dut(.hdmi_clk(refclk),.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),.touch_scl(scl),.touch_sda(sda),.uart_rx_pin(1'b1));
genvar sensor_bus;
generate for(sensor_bus=0;sensor_bus<3;sensor_bus=sensor_bus+1)begin: check_sensor_profile
 initial begin
  if(dut.u_top.touch_bus[sensor_bus].scanner.TOUCH_THRESHOLD!=7 ||
     dut.u_top.touch_bus[sensor_bus].scanner.RELEASE_THRESHOLD!=4)
   $fatal(1,"production board must select the film sensor thresholds on all buses");
 end
end endgenerate
task frame;begin @(posedge dut.u_top.ce);@(negedge dut.u_top.ce);end endtask
task sendpoint(input integer px,py,input valid);begin
 @(negedge dut.u_top.clk);points=0;points[20:0]={valid,10'(px),10'(py)};update=1;
 @(negedge dut.u_top.clk);update=0;repeat(4)frame();
end endtask
task tap(input integer px,py);begin sendpoint(px,py,1);sendpoint(0,0,0);end endtask
initial begin
 // Audio/control test: pixel rendering is verified separately by tb_menu_hdmi.
 force dut.u_top.u_scope.pixel_clk=1'b0;force dut.u_top.u_scope.pixel_clk_5x=1'b0;
 force dut.u_top.display_points=points;force dut.u_top.patch_done=update;
 wait(dut.u_top.audio_pll_lock);wait(!dut.u_top.rst);repeat(3)frame();
 if(dut.u_top.practice_active!==0)$fatal(1,"practice reset/clock connection");
 sendpoint(100,100,1);if(dut.u_top.u_core.gates==0)$fatal(1,"normal pad silent");sendpoint(0,0,0);
 sendpoint(950,550,1);if(dut.u_top.ui_page!=1 || dut.u_top.u_core.gates!=0)$fatal(1,"menu entry did not mute");
 sendpoint(300,350,1);if(dut.u_top.ui_page!=1)$fatal(1,"held entry finger navigated");sendpoint(0,0,0);
 tap(300,350);tap(300,350);sendpoint(700,300,1);
 if(!dut.u_top.demo_enable || dut.u_top.demo_a!={10'd700,6'd43})$fatal(1,"ADSR not applied through real top: %d",dut.u_top.demo_a);
 if(dut.u_top.u_core.gates!=0)$fatal(1,"setting touch played a note");sendpoint(0,0,0);
 sendpoint(950,550,1);sendpoint(100,100,1);
 if(dut.u_top.ui_page!=0 || dut.u_top.u_core.gates!=0)$fatal(1,"exit finger played a note");sendpoint(0,0,0);
 sendpoint(100,100,1);if(dut.u_top.u_core.gates==0)$fatal(1,"pad failed to resume");
 force dut.u_top.auto_mode=1'b1;force dut.u_top.song_sel=1'b1;
 force dut.u_top.full_song_gate=38'h0010200081; // C2, C3, C5, C6
 force dut.u_top.matrix_layout=led_layout;
 for(l=1;l<=3;l=l+1)begin
  led_layout=l;repeat(4)frame();
  if(dut.u_top.u_keyboard_led.frame!==48'h000600000006)$fatal(1,"song LEDs do not select C3-B5 in layout %0d: %h",l,dut.u_top.u_keyboard_led.frame);
 end
 release dut.u_top.auto_mode;release dut.u_top.song_sel;release dut.u_top.full_song_gate;release dut.u_top.matrix_layout;
 sendpoint(0,0,0);tap(950,550);tap(640,135);tap(640,343);
 if(dut.u_top.practice_active!==1 || dut.u_top.ui_page!=0 || dut.u_top.matrix_layout!=3)$fatal(1,"practice start through touch");
 repeat(4)frame();
 if(dut.u_top.u_core.gates!==0)$fatal(1,"score guidance must not generate sound");
 sendpoint(100,100,1);if(dut.u_top.u_core.gates===0 || ^dut.u_top.u_core.gates===1'bx)$fatal(1,"practice physical sound missing");
 sendpoint(0,0,0);if(dut.u_top.u_core.gates!==0)$fatal(1,"practice physical release");
 if(dut.u_top.fault)$fatal(1,"audio overrun");
 $display("PASS board menu: actual point pipeline, mute, ADSR/BLE shared state, exit quarantine and resumed performance, song LEDs in all layouts");$finish;
end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
