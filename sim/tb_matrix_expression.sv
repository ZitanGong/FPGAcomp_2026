`timescale 1ns/1ps
module tb_matrix_expression;
 reg clk=0,rst=1,en=1,ce=0,update=0;always #5 clk=~clk;
 reg[1:0]layout=0;reg[209:0]points=0;
 wire[3:0]gate;wire[127:0]target;wire[31:0]velocity;wire done,busy,overrun;wire[34:0]display_keys;
 reg[31:0]octave[0:2047],expected,held;integer mode,r,c,rows,cols,x,y,n,checks=0;
 matrix_expression dut(clk,rst,en,ce,update,points,{10{8'd128}},gate,target,velocity,busy,done,overrun,layout,display_keys);
 function integer natural(input integer col);begin case(col)0:natural=0;1:natural=2;2:natural=4;3:natural=5;4:natural=7;5:natural=9;default:natural=11;endcase end endfunction
 task commit;begin @(negedge clk);ce=1;@(negedge clk);ce=0;update=1;@(negedge clk);update=0;wait(done);@(negedge clk);if(overrun)$fatal(1,"expression overrun");end endtask
 initial begin
 $readmemh("rom/expression_octave_v19.hex",octave);
 repeat(5)@(negedge clk);rst=0;
 for(mode=0;mode<3;mode=mode+1)begin
  layout=mode;repeat(5)@(negedge clk);rows=mode==0?3:mode==1?5:4;cols=mode==2?8:7;
  for(r=0;r<rows;r=r+1)for(c=0;c<cols;c=c+1)begin
   points=0;commit();x=(2*c+1)*1024/(2*cols);y=(2*r+1)*576/(2*rows);
   points[0+:21]={1'b1,10'(x),10'(y)};commit();n=mode==0?r*12+natural(c):r*cols+c;
   expected=octave[(n%12)*128]<<(n/12);
   if(gate!==1 || target[31:0]!==expected)$fatal(1,"expression onset mode=%0d note=%0d got=%0d expected=%0d",mode,n,target[31:0],expected);
   if(mode!=0 && display_keys!==(35'd1<<n))$fatal(1,"actual-pitch highlight incorrect");
   held=target[31:0];points[0+:21]={1'b1,10'(x+2),10'(y)};commit();
   if(target[31:0]!==held)$fatal(1,"stationary two-pixel jitter detuned note");checks=checks+1;
  end
  points=0;commit();x=1024/(2*cols);y=576/(2*rows);points[0+:21]={1'b1,10'(x),10'(y)};commit();
  for(r=1;r<rows;r=r+1)begin
   y=(2*r+1)*576/(2*rows);points[0+:21]={1'b1,10'(x),10'(y)};commit();n=r*(mode==0?12:cols);
   expected=octave[(n%12)*128]<<(n/12);if(target[31:0]!==expected || gate!==1)$fatal(1,"vertical legato failed mode=%0d row=%0d",mode,r);
  end
  y=576/(2*rows);points[0+:21]={1'b1,10'(x),10'(y)};commit();
  if(target[31:0]!==octave[0])$fatal(1,"upward row return failed");
 end
 $display("PASS matrix expression: %0d natural/chromatic note centers, 2-pixel jitter rejection, three layouts and up/down row changes without gate retrigger",checks);$finish;
 end
 initial begin #5000000;$fatal(1,"expression timeout");end
endmodule
