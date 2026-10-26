`timescale 1ns/1ps
module tb_natural35_mapping;
reg clk=0,rst=1,update=0,ce=0,enable=0;always #10 clk=~clk;
reg[209:0]points=0;wire[34:0]keys,display_keys;wire[279:0]gains;wire done,busy,edone,overrun;wire[3:0]gate;wire[127:0]target;wire[31:0]velocity;
natural35_keymap k(clk,rst,2'd1,update,points,{10{8'd128}},keys,gains,done);
wire[23:0]voice_notes;wire[83:0]voice_points;
natural35_expression e(clk,rst,enable,ce,update,points,{10{8'd128}},gate,target,velocity,busy,edone,overrun,2'd1,display_keys,voice_notes,voice_points);
integer r,c,n,x,yy,start_y,end_y,cycles,mapper_cycles=0,max_cycles=0,sharp_hits=0;
reg counting=0,watch=0;reg[3:0]watch_gate=0;reg[31:0]notes[0:34],octave[0:2047];
reg[31:0]p,previous,sharp;reg[127:0]held;
always @(posedge clk)begin
 #1;
 if(overrun)$fatal(1,"unexpected mapper overrun");
 if(watch && gate!==watch_gate)$fatal(1,"held gesture retriggered gate");
end
always @(negedge clk)begin
 if(update)begin counting=1;mapper_cycles=0;end
 else if(counting)begin mapper_cycles=mapper_cycles+1;
  if(edone)begin counting=0;if(mapper_cycles>max_cycles)max_cycles=mapper_cycles;
   if(mapper_cycles>500)$fatal(1,"mapper completion exceeded500 clocks");end
 end
end
task commit;begin
 @(negedge clk);update=1;@(negedge clk);update=0;cycles=0;
 while((enable ? !edone : !done) && cycles<500)begin @(negedge clk);cycles=cycles+1;end
 if(cycles>=500)$fatal(1,"mapper/keymap failed to finish");
 @(negedge clk);
end endtask
initial begin
 $readmemh("rom/natural35_fcw.hex",notes);
 $readmemh("rom/expression_octave_v19.hex",octave);
 repeat(5)@(negedge clk);rst=0;repeat(5)@(negedge clk);
 for(r=0;r<5;r=r+1)for(c=0;c<7;c=c+1)begin
  points[0+:21]={1'b1,10'((2*c+1)*1024/14),10'((2*r+1)*576/10)};commit();
  n=(4-r)*7+c;if(keys!==(35'd1<<n))$fatal(1,"mapping r=%0d c=%0d keys=%h",r,c,keys);
 end
 enable=1;points=0;commit();
 points[0+:21]={1'b1,10'd73,10'd288};commit();
 if(gate!=1 || target[31:0]<notes[14]-32 || target[31:0]>notes[14]+32)$fatal(1,"centre is not C4: %d",target[31:0]);
 watch_gate=gate;watch=1;
 p=target[31:0];points[0+:21]={1'b1,10'd73,10'd230};commit();
 if(target[31:0]!==p)$fatal(1,"vertical mid-row changed onset octave");
 points[0+:21]={1'b1,10'd73,10'd172};commit();
 if(target[31:0]!==p)$fatal(1,"moving up changed onset octave");
 points[0+:21]={1'b1,10'd73,10'd403};commit();
 if(target[31:0]!==p)$fatal(1,"moving down changed onset octave");
 points[0+:21]={1'b1,10'd73,10'd0};commit();
 if(target[31:0]!==p)$fatal(1,"top edge changed onset octave");
 points[0+:21]={1'b1,10'd73,10'd575};commit();
 if(target[31:0]!==p)$fatal(1,"bottom edge changed onset octave");
 watch=0;
 enable=0;repeat(5)@(negedge clk);enable=1;
 points[0+:21]={1'b1,10'd40,10'd288};commit();
 if(target[31:0]<notes[14]-32 || target[31:0]>notes[14]+32)$fatal(1,"off-centre onset not quantized");
 points[0+:21]={1'b1,10'd219,10'd288};commit();
 if(target[31:0]<notes[15]-32 || target[31:0]>notes[15]+32)$fatal(1,"off-centre anchor leaked into D4 landing");
 p=target[31:0];points[0+:21]={1'b1,10'd220,10'd288};commit();
 if(target[31:0]!=p)$fatal(1,"one-coordinate jitter was not held");
 points[0+:21]={1'b1,10'd229,10'd288};commit();
 if(target[31:0]<=p)$fatal(1,"deliberate small vibrato was swallowed");
 repeat(16)commit();
 p=target[31:0];points[0+:21]={1'b1,10'd229,10'd289};commit();
 if(target[31:0]!==p)$fatal(1,"single-pixel vertical jitter changed settled pitch");
 points=0;commit();if(gate!=1)$fatal(1,"short dropout lost gate");
 points[21+:21]={1'b1,10'd233,10'd288};commit();
 if(gate!=1 || e.track[0]!=1 || e.new_voice!=0)$fatal(1,"nearby track handoff retriggered or stole slot");
 points=0;commit();
 repeat(128)begin ce=1;@(negedge clk);ce=0;@(negedge clk);end
 if(gate!=0)$fatal(1,"release grace did not expire");
 enable=0;repeat(5)@(negedge clk);enable=1;points=0;
 points[0+:21]={1'b1,10'd73,10'd288};
 points[21+:21]={1'b1,10'd365,10'd288};
 points[42+:21]={1'b1,10'd658,10'd288};
 points[63+:21]={1'b1,10'd950,10'd288};commit();
 if(gate!=15)$fatal(1,"four independent contacts unavailable");
 points[0+:21]=0;points[63+:21]=0;
 points[84+:21]={1'b1,10'd80,10'd288};
 points[105+:21]={1'b1,10'd945,10'd288};commit();
 if(gate!=15 || e.track[0]!=4 || e.track[3]!=5 || e.new_voice!=0)$fatal(1,"two simultaneous handoffs failed");
 // Restore a missing ID on the exact sample its grace would expire.
 points[84+:21]=0;commit();
 repeat(127)begin ce=1;@(negedge clk);ce=0;@(negedge clk);end
 points[84+:21]={1'b1,10'd80,10'd288};
 update=1;@(negedge clk);update=0;
 wait(e.state==1 && e.slot==0);@(negedge clk);ce=1;@(negedge clk);ce=0;
 repeat(500)@(negedge clk);
 if(gate!=15 || e.track[0]!=4)$fatal(1,"expiry/recovery boundary lost a voice");
 for(r=1;r<4;r=r+1)begin
  enable=0;repeat(5)@(negedge clk);enable=1;points=0;
  start_y=r*115+1;end_y=(2*r+3)*576/10;
  points[0+:21]={1'b1,10'd73,10'(start_y)};commit();p=target[31:0];
  for(yy=start_y+1;yy<=end_y;yy=yy+1)begin
   points[0+:21]={1'b1,10'd73,10'(yy)};commit();
   if(target[31:0]!==p)$fatal(1,"vertical edge gesture changed onset octave r=%d y=%d",r,yy);
  end
  points=0;commit();
  repeat(128)begin ce=1;@(negedge clk);ce=0;@(negedge clk);end
  if(gate!=0)$fatal(1,"vertical gesture release did not expire");
  ce=1;@(negedge clk);ce=0;@(negedge clk);
  points[0+:21]={1'b1,10'd73,10'(end_y)};commit();
  n=(3-r)*7;
  if(target[31:0]<notes[n]-32 || target[31:0]>notes[n]+32)$fatal(1,"fresh touch did not select new octave");
 end
 enable=0;repeat(5)@(negedge clk);enable=1;points=0;
 points[0+:21]={1'b1,10'd73,10'd288};commit();
 previous=target[31:0];sharp=(octave[128]>>1)<<2;watch_gate=1;watch=1;
 for(x=74;x<=219;x=x+1)begin
  points[0+:21]={1'b1,10'(x),10'(x%576)};commit();
  if(target[31:0]<previous)$fatal(1,"C-to-D glide reversed x=%0d",x);
  if(target[31:0]>sharp-sharp/400 && target[31:0]<sharp+sharp/400)sharp_hits=sharp_hits+1;
  if(x==146)begin
   repeat(16)commit();
   if(target[31:0]!==sharp)$fatal(1,"C-to-D glide missed exact C-sharp: got%0d expected%0d",target[31:0],sharp);
  end
  previous=target[31:0];
 end
 if(sharp_hits==0 || target[31:0]<notes[15]-32 || target[31:0]>notes[15]+32)$fatal(1,"continuous C-sharp/D landing missing");
 watch=0;enable=0;repeat(5)@(negedge clk);enable=1;points=0;
 points[0+:21]={1'b1,10'd73,10'd57};points[21+:21]={1'b1,10'd365,10'd172};
 points[42+:21]={1'b1,10'd658,10'd403};points[63+:21]={1'b1,10'd950,10'd518};commit();
 if(gate!==15)$fatal(1,"four independently anchored octaves unavailable");
 held=target;watch_gate=15;watch=1;
 for(yy=0;yy<=575;yy=yy+23)begin
  points[0+:21]={1'b1,10'd73,10'(yy)};
  points[21+:21]={1'b1,10'd365,10'(575-yy)};
  points[42+:21]={1'b1,10'd658,10'((yy+192)%576)};
  points[63+:21]={1'b1,10'd950,10'((yy+384)%576)};commit();
  if(target!==held || e.new_voice!=0)$fatal(1,"vertical gestures changed one of four anchored pitches y=%0d",yy);
 end
 watch=0;
 $display("Mapper maximum observed update latency: %0d clocks",max_cycles);
 $display("PASS natural35 mapping: all35 cells; continuous C/C-sharp/D; four independently locked octaves; tracking/dropout/release; fresh-touch octave selection");$finish;
end
initial begin #100000000;$fatal(1,"mapping timeout");end
endmodule
