`timescale 1ns/1ps
module tb_practice_counter_stage;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,menu_block=0,cmd_valid=0;reg[20:0]actual=0;
 reg[7:0]cmd=0,len=0;reg[95:0]data=0;
 wire changed,active,paused,finished,ready,flash;wire[159:0]status;
 wire[1:0]song,beat;wire[7:0]bpm;wire[19:0]elapsed;
 wire[2:0]feedback,count_in;wire[15:0]hits,misses;wire[20:0]guide,expected;
 practice_engine #(.CLK_HZ(10000)) dut(clk,rst,menu_block,actual,cmd_valid,cmd,len,data,
  changed,status,active,paused,finished,song,bpm,elapsed,beat,flash,feedback,hits,misses,guide,expected,count_in,ready);
 wire[159:0]reference_status;wire[20:0]reference_guide,reference_expected;
 wire[2:0]reference_count_in;
 practice_engine_before_counter_stage #(.CLK_HZ(10000)) reference_engine(
  .clk(clk),.rst(rst),.menu_block(menu_block),.actual(actual),
  .cmd_valid(cmd_valid),.cmd(cmd),.cmd_len(len),.cmd_data(data),
  .status(reference_status),.guide(reference_guide),.expected(reference_expected),.count_in(reference_count_in));
 reg[15:0]previous_reference_hits=0,previous_reference_misses=0,previous_hits=0,previous_misses=0;
 reg clear_pending=1;integer compared_cycles=0;
 always @(negedge clk)begin
  if(rst)begin
   previous_reference_hits=0;previous_reference_misses=0;previous_hits=0;previous_misses=0;clear_pending=1;
  end else begin
   compared_cycles=compared_cycles+1;
   if(status[127:0]!==reference_status[127:0] || guide!==reference_guide || expected!==reference_expected || count_in!==reference_count_in)
    $fatal(1,"Counter pipeline changed guidance/judgement/protocol cycle %0d",compared_cycles);
   if(clear_pending)begin
    if(hits!==0 || misses!==0)$fatal(1,"Pending score leaked across reset/restart");
   end else begin
    if(hits!==previous_reference_hits || misses!==previous_reference_misses)
     $fatal(1,"Score pipeline mismatch cycle %0d: hits %0d/%0d misses %0d/%0d",compared_cycles,hits,previous_reference_hits,misses,previous_reference_misses);
    if((hits!=previous_hits || misses!=previous_misses) && !changed)$fatal(1,"Committed score change missing notification");
   end
   previous_reference_hits=reference_status[143:128];previous_reference_misses=reference_status[159:144];
   previous_hits=hits;previous_misses=misses;clear_pending=reference_engine.restart;
  end
 end
 task send(input[7:0]c,input[7:0]n,input[95:0]d);begin
  @(negedge clk);cmd=c;len=n;data=d;cmd_valid=1;
  @(negedge clk);cmd_valid=0;repeat(14)@(negedge clk);
 end endtask
 task ms(input integer n);begin repeat(n*10)@(negedge clk);end endtask
 task until_time(input integer t);integer timeout;begin
  timeout=0;while(elapsed<t && timeout<100000)begin @(negedge clk);timeout=timeout+1;end
  if(timeout>=100000)$fatal(1,"time stalled %d",elapsed);
 end endtask
 function[15:0]crc16(input[15:0]c,input[7:0]d);integer i;reg[15:0]v;begin
  v=c^{d,8'd0};for(i=0;i<8;i=i+1)v=v[15]?(v<<1)^16'h1021:v<<1;crc16=v;
 end endfunction
 reg[63:0]ev[0:7];reg[15:0]crc;integer i,j;reg[19:0]saved;
 task begin_upload(input[15:0]check);begin send('h53,8,{32'd0,8'h47,check,16'd120,16'd8,8'd1});end endtask
 task upload;begin for(i=0;i<8;i=i+1)send('h54,11,{8'd0,ev[i],16'(i),8'h47});end endtask
 initial begin
  ev[0]=(64'd1<<41)|(64'd1<<20);ev[1]=400;
  ev[2]=(64'd2<<41)|(64'd2<<20)|500;ev[3]=900;
  ev[4]=(64'd4<<41)|(64'd4<<20)|1000;ev[5]=1400;
  ev[6]=(64'd8<<41)|(64'd8<<20)|1500;ev[7]=1900;
  crc=16'hffff;for(i=0;i<8;i=i+1)for(j=0;j<8;j=j+1)crc=crc16(crc,ev[i]>>(j*8));
  repeat(5)@(negedge clk);rst=0;ms(2);
  begin_upload(crc);if(ready)$fatal(1,"partial upload visible");
  send('h54,11,{8'd0,ev[1],16'd1,8'h47});if(status[87:80]!=3 || status[55:40]!=0)$fatal(1,"out of order accepted");
  send('h54,11,{8'd0,ev[0],16'd0,8'h46});if(status[55:40]!=0)$fatal(1,"wrong token accepted");
  send('h55,1,'h47);if(ready)$fatal(1,"incomplete committed");
  upload();send('h54,11,{8'd0,ev[7],16'd7,8'h47});
  if(status[55:40]!=8)$fatal(1,"duplicate advanced sequence");
  send('h55,1,'h47);if(!ready || status[87:80]!=0)$fatal(1,"valid CRC failed %h",status);
  send('h55,1,'h47);if(!ready || status[87:80]!=0)$fatal(1,"commit retry not idempotent");
  send('h51,1,3);menu_block=1;send('h50,1,1);ms(300);
  if(elapsed!=0 || count_in!=4 || expected!=0)$fatal(1,"menu advanced practice");
  menu_block=0;ms(2005);if(count_in!=0 || expected!=1)$fatal(1,"count-in/first duration %h %d",expected,count_in);
  actual=1;ms(5);actual=0;ms(5);if(hits!=1)$fatal(1,"on-time strike %d",hits);
  until_time(450);if(expected!=0)$fatal(1,"note length ignored");
  until_time(580);actual=2;ms(3);actual=0;ms(3);if(hits!=2 || feedback!=3)$fatal(1,"late classification");
  until_time(940);actual=4;ms(3);actual=0;ms(3);if(hits!=3 || feedback!=2)$fatal(1,"early classification %d %d",hits,feedback);
  send('h50,1,2);saved=elapsed;ms(700);if(elapsed!=saved || guide!=0)$fatal(1,"pause advanced or lit");
  send('h50,1,1);until_time(1630);if(misses!=1 || feedback!=4)$fatal(1,"missing strike %d %d",misses,feedback);
  until_time(1900);ms(5);if(!finished || !paused || expected!=0)$fatal(1,"not finished");
  send('h50,1,0);begin_upload(crc^16'h1);upload();send('h55,1,'h47);
  if(ready || status[87:80]!=5)$fatal(1,"bad CRC accepted");
  send('h56,1,'h47);begin_upload(crc);ms(10010);if(status[11] || ready || status[87:80]!=7)$fatal(1,"timeout retained partial");
  send('h51,1,0);send('h52,2,240);send('h50,1,1);ms(1100);
  if(elapsed<190 || elapsed>210)$fatal(1,"tempo 240 %d",elapsed);
  // Overlapping onsets must retain independent per-key judgement deadlines.
  send('h50,1,0);actual=0;
  ev[0]=(64'd3<<41)|(64'd3<<20);ev[1]=(64'd4<<41)|(64'd7<<20)|80;
  ev[2]=(64'd3<<20)|300;ev[3]=(64'd2<<20)|400;ev[4]=500;
  ev[5]=(64'd2<<41)|(64'd2<<20)|600;ev[6]=800;ev[7]=900;
  crc=16'hffff;for(i=0;i<8;i=i+1)for(j=0;j<8;j=j+1)crc=crc16(crc,ev[i]>>(j*8));
  begin_upload(crc);upload();send('h55,1,'h47);send('h51,1,3);send('h50,1,1);
  ms(2005);until_time(100);actual=2;ms(2);
  until_time(130);if(hits!=1 || misses!=1)$fatal(1,"overlap delayed old deadline %d %d",hits,misses);
  until_time(170);actual=6;ms(2);if(hits!=2 || feedback!=3)$fatal(1,"overlap lost new deadline");
  actual=2;until_time(725);if(misses!=2 || hits!=2)$fatal(1,"held key falsely retriggered");
  until_time(900);ms(5);if(!finished)$fatal(1,"overlap did not finish");
  // Every physical guide bit may be due together, independent of audio voices.
  send('h50,1,0);actual=0;
  for(i=0;i<4;i=i+1)begin
   ev[i*2]=(64'h1fffff<<41)|(64'h1fffff<<20)|64'(i*500);
   ev[i*2+1]=i*500+100;
  end
  crc=16'hffff;for(i=0;i<8;i=i+1)for(j=0;j<8;j=j+1)crc=crc16(crc,ev[i]>>(j*8));
  begin_upload(crc);upload();send('h55,1,'h47);send('h51,1,3);send('h50,1,1);ms(2005);
  actual=21'h1fffff;ms(2);actual=0;if(hits!=21)$fatal(1,"21-key hit count %d",hits);
  until_time(630);if(misses!=21)$fatal(1,"21-key miss count %d",misses);
  until_time(1040);actual=21'h1fffff;ms(2);actual=0;
  if(hits!=42 || feedback!=1)$fatal(1,"on-time boundary %d %d",hits,feedback);
  until_time(1621);ms(2);if(misses!=42 || !finished)$fatal(1,"final 21-key count %d",misses);
  $display("PASS counter equivalence cycles %0d",compared_cycles);
  $display("PASS practice: upload CRC/token/order/event+commit retry/timeout, builtins, count-in, timing, duration, pause, early/late/miss, staggered chords, modulo wrap, no held retrigger and 21-key counts");$finish;
 end
 initial begin #100000000;$fatal(1,"watchdog");end
endmodule
