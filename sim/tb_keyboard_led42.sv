`timescale 1ns/1ps
module tb_keyboard_led42;
 reg clk=0,rst=1;
 always #5 clk=~clk;
 reg [1:0] layout=3;
 reg [34:0] keys=0;
 wire data,sclk,lat;reg practice=0;reg[20:0]guide=0,actual=0;
 keyboard_led42 #(.SPLIT_GUIDE(1),.CLK_HZ(100),.SHIFT_HZ(10),.REFRESH_N(100)) dut(.*);
 reg [47:0] shift=0,latched=0;
 integer edges=0,frames=0,k,r,c,bitidx,j,l;
 reg [47:0] expected;
 always @(posedge sclk)begin
  if(lat)$fatal(1,"clock during latch");
  shift={shift[46:0],data};edges=edges+1;
 end
 always @(posedge lat)begin
  if(edges!=48)$fatal(1,"not 48 edges: %0d",edges);
  if(sclk)$fatal(1,"latch while clock high");
  latched=shift;edges=0;frames=frames+1;
 end
 // Allow completion of the previous snapshot and then the new snapshot.
 task check(input [47:0] want);
  integer f;
  begin
   f=frames;wait(frames>=f+2);#1;
   if(latched!==want)$fatal(1,"frame mismatch got=%h want=%h",latched,want);
  end
 endtask
 initial begin
  repeat(5)@(negedge clk);rst=0;check(0);
  for(l=1;l<=3;l=l+1)begin
  layout=l;
  for(k=7;k<28;k=k+1)begin
   @(negedge clk);keys=35'b1<<k;expected=0;
   r=3-k/7;c=k%7;
   // Independent PCB model: two consecutive LED numbers per key;
   // seven outputs per package, Q0 unused.
   for(j=0;j<2;j=j+1)begin
    bitidx=(r*14+c*2+j)/7*8+1+(r*14+c*2+j)%7;
    expected[bitidx]=1;
   end
   check(expected);
  end
  end
  keys={35{1'b1}};check(48'hfefefefefefe);
  layout=1;check(48'hfefefefefefe);layout=2;check(48'hfefefefefefe);layout=0;check(0);
  layout=3;keys=35'b1;check(0);keys=35'b1<<34;check(0);
  keys=35'h155555555;check(48'h3298cc663298);
  practice=1;keys=0;
  for(k=0;k<21;k=k+1)begin
   r=2-k/7;c=k%7;bitidx=(r*14+c*2)/7*8+1+(r*14+c*2)%7;
   guide=21'b1<<k;actual=0;expected=48'b1<<bitidx;check(expected);
   bitidx=(r*14+c*2+1)/7*8+1+(r*14+c*2+1)%7;
   guide=0;actual=21'b1<<k;expected=48'b1<<bitidx;check(expected);
  end
  practice=0;
  // Reset partway through a transfer: reset the external chain model too.
  @(negedge clk);rst=1;repeat(3)@(negedge clk);
  edges=0;keys=0;rst=0;check(0);
  $display("PASS LED42: 21 pairs, 48 serial clocks, six QA holes, polyphony, all layouts C3-B5, outer octave blanking, reset");
  $finish;
 end
 initial begin #2000000;$fatal(1,"timeout");end
endmodule
