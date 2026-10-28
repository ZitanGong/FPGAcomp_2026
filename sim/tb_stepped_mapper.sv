`timescale 1ns/1ps
module tb_stepped_mapper;
 reg clk=0,rst=1,update=0;always #5 clk=~clk;
 reg[209:0]points=0;wire[3:0]gate;wire[127:0]target;
 wire done,overrun;wire[23:0]notes;
 reg[31:0]octave[0:2047];integer row,x,n,count=0;reg[59:0]seen=0;
 natural35_expression dut(.clk(clk),.rst(rst),.enable(1'b1),.ce(1'b0),.update(update),
 .points(points),.track_velocity({10{8'd128}}),.gate(gate),.target(target),
 .done(done),.overrun(overrun),.layout(2'd1),.stepped(1'b1),.chromatic_notes(notes));
 task commit;begin
  @(negedge clk);update=1;@(negedge clk);update=0;wait(done);@(negedge clk);
  if(overrun)$fatal(1,"mapper overrun");
 end endtask
 initial begin
  $readmemh("rom/expression_octave_v19.hex",octave);
  for(row=0;row<5;row=row+1)begin
   rst=1;points=0;repeat(5)@(negedge clk);rst=0;
   for(x=0;x<1024;x=x+1)begin
    points[20:0]={1'b1,10'(x),10'(row*115+58)};commit();n=notes[5:0];
    if(gate!=1 || n>59)$fatal(1,"mapper gate/range");
    if(target[31:0]!==((octave[(n%12)*128]>>1)<<(n/12)))$fatal(1,"fractional pitch escaped quantizer");
    seen[n]=1;count=count+1;
   end
  end
  if(seen!=={60{1'b1}})$fatal(1,"missing semitones %h",seen);
  $display("PASS stepped mapper: %0d x positions, all60 pitches, no fractional targets",count);$finish;
 end
 initial begin #20000000;$fatal(1,"mapper timeout");end
endmodule
