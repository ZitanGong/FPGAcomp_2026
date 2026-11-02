`timescale 1ns/1ps
module tb_menu_display;
reg clk=0,rst=1;always #5 clk=~clk;reg[2:0]cat=1,item=1;reg signed[15:0]bend=0;wire[15:0]value;reg[1:0]test_mode=0;
menu_value v(.clk(clk),.rst(rst),.category(cat),.item(item),.note(6'd14),.timbre(2'd1),.layout(2'd1),.volume(3'd5),.expression(1'b0),.enabled(1'b1),
 .a(16'd25635),.d(16'd5127),.s(16'd65535),.r(16'd41016),.bend(bend),.note_cents(-16'sd200),
 .fx_enable(1'b1),.delay_n(14'd12817),.feedback(16'd24576),.fx_wet(16'd32768),.rv_enable(1'b1),.rv_wet(16'd8192),.decay(2'd2),.damping(2'd1),.test_mode(test_mode),.value(value));
reg[15:0]a=16000,d=24000,s=40000,r=50000;reg[9:0]column=0;wire[9:0]ordinate;
envelope_plot plot(clk,rst,a,d,s,r,column,ordinate);
task check(input[2:0]c,i,input signed[15:0]expected);begin cat=c;item=i;repeat(8)@(negedge clk);if(value!==expected)$fatal(1,"display %d/%d got %d expected %d",c,i,$signed(value),expected);end endtask
integer k,previous;
initial begin
 repeat(5)@(negedge clk);rst=0;
 check(1,1,500);check(1,2,100);check(1,3,100);check(1,4,800);
 check(3,1,250);check(3,2,75);check(3,3,100);check(3,5,25);
 check(2,1,-200);bend=-3575;check(2,2,-200);bend=0;check(2,2,0);bend=4013;check(2,2,200);
 for(k=0;k<4;k=k+1)begin test_mode=k;check(4,2,k==0?3:3-k);end
 repeat(5000)@(negedge clk);
 if(plot.state!=0 || plot.line_y[0]!=560 || plot.line_y[62]!=304 || plot.line_y[349]!=404 || plot.line_y[640]!=404 || plot.line_y[963]!=560 || plot.line_y[1023]!=560)$fatal(1,"envelope anchors/deadline");
 for(k=0;k<1024;k=k+1)begin
  column=k;repeat(2)@(negedge clk);if(ordinate<304 || ordinate>560)$fatal(1,"graph bounds");
  if(k>0 && k<=62 && ordinate>previous)$fatal(1,"attack monotonic");
  if(k>62 && ordinate<previous)$fatal(1,"decay/release monotonic");previous=ordinate;
 end
 a=0;s=65535;repeat(5000)@(negedge clk);if(plot.line_y[0]!=304 || plot.line_y[349]!=305)$fatal(1,"zero attack/full sustain");
 $display("PASS display: four full-key selection states, milliseconds, percentages, signed cents, exact envelope anchors, bounds, monotonicity and refresh deadline");$finish;
end
endmodule
