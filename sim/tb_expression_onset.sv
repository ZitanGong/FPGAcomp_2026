`timescale 1ns/1ps
module tb_expression_onset;
GSR GSR(.GSRI(1'b1));tri1[2:0]scl,sda;
reg [209:0] points=0;reg update=0,test_ce=0;integer phase=0,n,offset,checks=0;
top #(.TOUCH_PATCH(1),.TOUCH_AUDIO(1)) dut(.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
 .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(1'b1),.hdmi_clk(1'b0));
always @(negedge dut.clk)begin phase=(phase+1)%1024;test_ce=phase==0;end
initial begin
 force dut.ce=test_ce;force dut.display_points=points;force dut.patch_done=update;
 force dut.patch_track_velocity={10{8'd128}};
 repeat(5)@(negedge dut.clk);force dut.por=0;
 force dut.timbre=1;force dut.expression_enabled=1;
 repeat(3)begin @(posedge test_ce);@(negedge test_ce);end
 for(offset=980;offset<994;offset=offset+1)begin
  force dut.expression_enabled=0;points=0;
  repeat(2)begin @(posedge test_ce);@(negedge test_ce);end
  force dut.expression_enabled=1;
  repeat(2)begin @(posedge test_ce);@(negedge test_ce);end
  wait(phase==offset);@(negedge dut.clk);
  points[9*21 +: 21]={1'b1,(offset%2 ? 10'd365 : 10'd219),10'd250};update=1;
  @(negedge dut.clk);update=0;n=0;
  while(!dut.engine_gate[0] && n<2200)begin @(negedge dut.clk);n=n+1;end
  if(n>=2200)$fatal(1,"no onset offset=%0d",offset);
  if(n>1100)$fatal(1,"unexpected control latency offset=%0d clocks=%0d",offset,n);
  if(dut.u_core.u_synth.fcw[0]!==dut.expression_target[31:0])
   $fatal(1,"gate before first FCW ready offset=%0d fcw=%d target=%d",offset,dut.u_core.u_synth.fcw[0],dut.expression_target[31:0]);
  $display("EDGE %0d %0d",offset,n);checks=checks+1;
 end
 $display("PASS onset edge: %0d mapper completions around audio CE, first gate always follows initialized FCW",checks);$finish;
end
initial begin #2000000;$fatal(1,"onset timeout");end
endmodule
