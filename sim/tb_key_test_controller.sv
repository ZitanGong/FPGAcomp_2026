`timescale 1ns/1ps
module tb_key_test_controller;
reg clk=0;always #5 clk=~clk;reg rst=1,start=0;reg[1:0]selection=0;
wire[1:0]mode;wire[34:0]gate;wire[63:0]status;wire changed;
key_test_controller #(.CLK_HZ(10000),.DURATION_MS(50)) dut(clk,rst,start,selection,mode,gate,status,changed);
task command(input[1:0]m);begin @(negedge clk);selection=m;start=1;@(negedge clk);start=0;end endtask
task ms(input integer n);begin repeat(n*10)@(negedge clk);end endtask
integer m,i,count;reg[34:0]expected;
initial begin
 repeat(4)@(negedge clk);rst=0;
 for(m=1;m<=3;m=m+1)begin
  command(m);if(gate!=0 || mode!=m)$fatal(1,"must release before layout settles");
  ms(19);if(gate!=0)$fatal(1,"layout setup too short");ms(2);
  expected=0;for(i=0;i<35;i=i+1)if(m==1 || (i>=7 && (m==2 || i<28)))expected[i]=1;
  if(gate!==expected)$fatal(1,"full layout mask mismatch mode %d",m);
  count=0;for(i=0;i<35;i=i+1)count=count+gate[i];
  if(count!=(m==1?35:m==2?28:21))$fatal(1,"not ALL keys at once");
  if(status[7:0]!=1 || status[15:8]!=3 || status[23:16]!=m || status[47:40]!=count)$fatal(1,"status fields");
  ms(48);if(gate!==expected)$fatal(1,"gate duration too short");ms(2);
  if(gate!=0 || mode!=0)$fatal(1,"automatic release missing");
 end
 command(1);ms(21);command(3);if(gate!=0)$fatal(1,"layout switch not released");ms(21);
 command(0);if(gate!=0 || mode!=0)$fatal(1,"manual stop");
 command(2);ms(21);rst=1;ms(1);if(gate!=0 || mode!=0)$fatal(1,"reset");
 $display("PASS full-key test: 21/28/35 simultaneous masks, correct ranges, layout release gap, timeout, stop and reset");$finish;
end
endmodule
