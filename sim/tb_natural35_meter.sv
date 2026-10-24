`timescale 1ns/1ps
module tb_natural35_meter;
reg clk=0,rst=1,valid=0;always #10 clk=~clk;
reg signed[15:0]pcm=0;wire[5:0]level;
natural35_peak_meter m(clk,rst,valid,pcm,level);
reg[13:0]x=0,y=0;reg[5:0]draw_level=0;reg[34:0]keys=0;
wire[23:0]color;wire region;
natural35_meter_hdmi d(clk,rst,x,y,draw_level,keys,color,region,35'd1);
task reset;begin rst=1;repeat(3)@(negedge clk);rst=0;end endtask
task window(input signed[15:0]sample);integer n;begin
 for(n=0;n<128;n=n+1)begin pcm=sample;valid=1;@(negedge clk);valid=0;repeat(130)@(negedge clk);end
end endtask
task pixel(input integer px,py,input[23:0]expected);begin
 x=px;y=py;repeat(8)@(negedge clk);
 if(!region || color!==expected)$fatal(1,"pixel %0d,%0d got %h wanted %h",px,py,color,expected);
end endtask
integer n;
initial begin
 reset();window(0);if(level!=0)$fatal(1,"silence");
 window(32767);if(level!=60)$fatal(1,"positive near-full-scale %d",level);
 window(-32768);if(level!=60)$fatal(1,"negative full-scale %d",level);
 reset();window(16384);if(level!=53)$fatal(1,"half amplitude expected -7 dB floor: %d",level);
 reset();window(1036);if(level!=30)$fatal(1,"-30 dBFS %d",level);
 for(n=0;n<132;n=n+1)window(0);if(level!=0)$fatal(1,"meter failed to decay");
 draw_level=30;pixel(45,440,24'h00d8ff);pixel(645,440,24'h1c3040);
 keys=35'd1<<34;pixel(1169,600,24'h00d8ff);pixel(81,600,24'hffbf40);
 $display("PASS natural35 meter: silence, both PCM extrema, calibrated thresholds, decay,35th key,8-clock pixels");$finish;
end
initial begin #100000000;$fatal(1,"timeout");end
endmodule
