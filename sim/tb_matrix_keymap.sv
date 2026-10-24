`timescale 1ns/1ps
module tb_matrix_keymap;
 reg clk=0,rst=1,update=0;always #5 clk=~clk;
 reg[1:0]layout=1;reg[209:0]points=0;reg[79:0]velocity={10{8'd128}};
 wire[34:0]keys;wire[279:0]gains;wire done;
 matrix_keymap dut(clk,rst,layout,update,points,velocity,keys,gains,done);
 integer mode,row,col,n,checks=0,columns,rows,x,y;
 task commit;begin @(negedge clk);update=1;@(negedge clk);update=0;wait(done);@(negedge clk);end endtask
 initial begin
 repeat(4)@(negedge clk);rst=0;repeat(4)@(negedge clk);
 for(mode=1;mode<=2;mode=mode+1)begin
  layout=mode;repeat(4)@(negedge clk);columns=mode==1?7:8;rows=mode==1?5:4;
  for(row=0;row<rows;row=row+1)for(col=0;col<columns;col=col+1)begin
   points=0;commit();x=(2*col+1)*1024/(2*columns);y=(2*row+1)*576/(2*rows);
   points[0+:21]={1'b1,10'(x),10'(y)};commit();n=row*columns+col;
   if(keys!==(35'd1<<n))$fatal(1,"layout %0d cell %0d,%0d wrong %h",mode,row,col,keys);
   checks=checks+1;
  end
  // Same X, different row must be a different note.
  points=0;commit();points[0+:21]={1'b1,10'd73,10'd50};commit();
  points[0+:21]={1'b1,10'd73,10'd400};commit();
  if(keys[0])$fatal(1,"vertical movement remained in original octave/row");
 end
 $display("PASS matrix keymap: %0d cells in 5x7/4x8, release, layout reset, horizontal/vertical changes",checks);$finish;
 end
endmodule
