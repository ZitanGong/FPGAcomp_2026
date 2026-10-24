`timescale 1ns/1ps
module tb_performance_pitch;
reg clk=0,rst=1,ce=0;always #5 clk=~clk;
reg[1:0]t=0;reg signed[15:0]bend=0;reg[31:0]fcw=32'd21917424;
natural35_voice v(.clk(clk),.rst(rst),.ce(ce),.gate(1'b1),.timbre(t),.pitch_bend(bend),.fcw(fcw),.piano_in(16'd0),.a_n(16'd0),.d_n(16'd0),.s_lv(16'd65535),.r_n(16'd0),.div_quo(16'd0),.div_rem(16'd0));
integer i,j;reg signed[63:0]expected;reg[31:0]old_phase;
initial begin repeat(5)@(negedge clk);rst=0;
for(i=0;i<4;i=i+1)begin t=i;
for(j=0;j<3;j=j+1)begin
bend=j==0?-3575:j==1?0:4013;
repeat(5)@(negedge clk);
expected=$signed({1'b0,fcw})*$signed(bend);expected=fcw+(expected>>>15);
if(v.fcw_eff!==(i<2?expected[31:0]:fcw))$fatal(1,"FCW mismatch");
old_phase=v.phase;ce=1;@(negedge clk);ce=0;
if(v.phase!==old_phase+(i<2?expected[31:0]:fcw))$fatal(1,"phase reset or wrong step");
end end
$display("PASS realtime bend: sine/organ +/-200 cents and zero; phase continuous; piano/pluck excluded");$finish;end
endmodule
