`timescale 1ns/1ps
module tb_keymap_guard;
reg clk=0,rst=1,update=0;always #5 clk=~clk;
reg[1:0]layout=0;reg[209:0]points=0;reg[79:0]velocity=0;
wire[34:0]keys,old_keys;wire[279:0]gains,old_gains;wire done,old_done;
natural35_keymap dut(clk,rst,layout,update,points,velocity,keys,gains,done);
natural35_keymap_before_guard old(clk,rst,layout,update,points,velocity,old_keys,old_gains,old_done);
integer mode,n,f,xx,yy,frames=0,cycles=0;
always @(posedge clk)begin
 #1;if(!rst)begin
  if({keys,gains,done} !== {old_keys,old_gains,old_done})$fatal(1,"guard pipeline changed output/cycle mode=%0d frame=%0d",layout,frames);
  cycles=cycles+1;
 end
end
initial begin
 repeat(3)@(negedge clk);rst=0;
 for(mode=1;mode<=3;mode=mode+1)begin
  layout=mode;repeat(3)@(negedge clk);
  for(n=0;n<2048;n=n+1)begin
   for(f=0;f<10;f=f+1)begin
    // Forward/backward sweeps and +/-3 jitter exercise both guard edges;
    // ten independent IDs, releases/reuse and shared-key gain selection.
    xx=((n>>1)+f*103+(n[0]?3:0))%1024;
    yy=((n>>1)+f*59+(n[0]?3:0))%576;
    points[f*21+:21]={1'b1,10'(xx),10'(yy)};
    if((n+f)%17==0)points[f*21+20]=0;
    velocity[f*8+:8]=8'(1+(n+f*13)%128);
   end
   update=1;@(negedge clk);update=0;
   wait(done);@(negedge clk);frames=frames+1;
  end
 end
 $display("PASS keymap guard: %0d ten-contact frames, %0d cycle-exact comparisons, all layouts, guard edges, jitter, release/reuse and gains",frames,cycles);$finish;
end
endmodule
