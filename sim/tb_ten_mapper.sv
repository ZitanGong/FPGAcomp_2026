`timescale 1ns/1ps
module tb_ten_mapper;
 reg clk=0,rst=1,update=0;always #5 clk=~clk;
 reg[209:0]points=0;wire[9:0]gate;wire[319:0]target;wire[59:0]notes;
 wire done,overrun;integer i,x,n;
 reg[31:0]octave[0:2047];
 natural35_expression #(.VOICES(10)) dut(.clk(clk),.rst(rst),.enable(1'b1),.ce(1'b0),.update(update),
 .points(points),.track_velocity({10{8'd128}}),.gate(gate),.target(target),
 .done(done),.overrun(overrun),.layout(2'd1),.stepped(1'b1),.chromatic_notes(notes));
 initial begin
 $readmemh("rom/expression_octave_v19.hex",octave);
 repeat(5)@(negedge clk);rst=0;
 for(x=0;x<1024;x=x+1)begin
 for(i=0;i<10;i=i+1)points[i*21+:21]={1'b1,10'((x+i*73)%1024),10'((i%5)*115+58)};
 @(negedge clk);update=1;@(negedge clk);update=0;wait(done);@(negedge clk);
 if(gate!==10'h3ff || overrun)$fatal(1,"ten mapper allocation");
 for(i=0;i<10;i=i+1)begin
 n=notes[i*6+:6];
 if(n>59 || target[i*32+:32]!==((octave[(n%12)*128]>>1)<<(n/12)))$fatal(1,"voice %0d pitch",i);
 end
 end
 $display("PASS ten mapper: 10240 independent stepped targets, all ten voices allocated");$finish;
 end
endmodule
