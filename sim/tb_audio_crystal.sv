`timescale 1ns/1ps
module tb_audio_crystal;
 reg refclk=0; always #10 refclk=~refclk;
 wire clk,lock; reg rst=1;
 Gowin_PLL_HDMI #(.MDIV(21),.ODIV0(20),.OUTPUT1_ENABLE("FALSE")) pll(lock,clk,,refclk);
 wire pixel,serial,video_lock;
 Gowin_PLL_HDMI video(video_lock,pixel,serial,refclk);
 reg video_checked=0;
 realtime pixel_start,serial_start;
 initial begin
  wait(video_lock===1'b1);repeat(10)@(posedge pixel);
  pixel_start=$realtime;repeat(1000)@(posedge pixel);
  if(($realtime-pixel_start)/1000<13.330 || ($realtime-pixel_start)/1000>13.337)
   $fatal(1,"HDMI pixel clock changed");
  serial_start=$realtime;repeat(1000)@(posedge serial);
  if(($realtime-serial_start)/1000<2.664 || ($realtime-serial_start)/1000>2.670)
   $fatal(1,"HDMI serializer clock changed");
  video_checked=1;
 end
 wire ce; wire bclk,lrck,sd,mclk,under,over;
 i2s_tx tx(clk,rst,16'sd0,1'b0,ce,bclk,lrck,sd,mclk,under,over);
 realtime start_time,period_ns; integer i,cycles=0,edges=0,last=0;
 always @(posedge clk)if(!rst)begin
  cycles=cycles+1;
  if(ce)begin
   if(edges>0 && cycles-last!=1024)$fatal(1,"I2S cadence changed");
   last=cycles;edges=edges+1;
  end
 end
 initial begin
  wait(lock===1'b1); repeat(10)@(posedge clk);
  start_time=$realtime; repeat(5250)@(posedge clk);
  period_ns=($realtime-start_time)/5250;
  if(period_ns<19.045 || period_ns>19.051)$fatal(1,"audio PLL frequency %f ns",period_ns);
  @(negedge clk);rst=0;repeat(8192)@(negedge clk);
  if(edges<7)$fatal(1,"missing sample strobes");
  if(!video_checked)$fatal(1,"HDMI check did not complete");
  $display("PASS audio crystal: period=%f ns, frame=1024 clocks",period_ns);$finish;
 end
 initial begin #2000000;$fatal(1,"PLL did not lock");end
endmodule
