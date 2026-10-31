`timescale 1ns/1ps
module tb_ten_piano_default;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=1,ce=0;always #5 clk=~clk;
 reg[41:0]gate=0;
 reg[1343:0]fcw=0;wire[671:0]a,b;
 reg[31:0]notes[0:34];integer i,n;
 natural38_piano_bank #(.EXPRESSION(1),.EXPR_VOICES(4)) old4(.clk(clk),.rst(rst),.ce(ce),
 .v_gate(gate),.v_enable({42{1'b1}}),.v_fcw(fcw),.v_pcm(a),.expression_active(1'b0),.expression_notes(24'd0));
 natural38_piano_bank #(.EXPRESSION(1),.EXPR_VOICES(10)) new10(.clk(clk),.rst(rst),.ce(ce),
 .v_gate(gate),.v_enable({42{1'b1}}),.v_fcw(fcw),.v_pcm(b),.expression_active(1'b0),.expression_notes(60'd0));
 initial begin
 $readmemh("rom/natural35_fcw.hex",notes);
 for(i=0;i<42;i=i+1)fcw[i*32+:32]=notes[i%35];
 repeat(4)@(negedge clk);rst=0;
 for(n=0;n<300;n=n+1)begin
 @(negedge clk);ce=1;gate=n<150?42'h3ffffffffff:0;
 @(negedge clk);ce=0;repeat(1022)@(negedge clk);
 if(a!==b)$fatal(1,"normal piano changed sample %0d",n);
 if(new10.ENG[0].ephase!=0 || new10.ENG[1].ephase!=0)$fatal(1,"1024 deadline");
 end
 $display("PASS ten piano default: 12600 sample comparisons, attack/release, 1024-clock deadline");$finish;
 end
endmodule
