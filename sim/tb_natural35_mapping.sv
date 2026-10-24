`timescale 1ns/1ps
module tb_natural35_mapping;
reg clk=0,rst=1,update=0,ce=0,enable=0;always #10 clk=~clk;
reg[209:0]points=0;wire[34:0]keys,display_keys;wire[279:0]gains;wire done,busy,edone,overrun;wire[3:0]gate;wire[127:0]target;wire[31:0]velocity;
natural35_keymap k(clk,rst,2'd1,update,points,{10{8'd128}},keys,gains,done);
wire[23:0]voice_notes;
natural35_expression e(clk,rst,enable,ce,update,points,{10{8'd128}},gate,target,velocity,busy,edone,overrun,2'd1,display_keys,voice_notes);
integer r,c,n,yy,start_y,end_y,mapper_cycles=0,max_cycles=0;reg counting=0;reg[31:0]notes[0:34];reg[31:0]p;
always @(negedge clk)begin
 if(update)begin counting=1;mapper_cycles=0;end
 else if(counting)begin mapper_cycles=mapper_cycles+1;
  if(edone)begin counting=0;if(mapper_cycles>max_cycles)max_cycles=mapper_cycles;
   if(mapper_cycles>500)$fatal(1,"mapper completion exceeded500 clocks");end
 end
end
task commit;begin @(negedge clk);update=1;@(negedge clk);update=0;repeat(500)@(negedge clk);end endtask
initial begin
 $readmemh("rom/natural35_fcw.hex",notes);
 repeat(5)@(negedge clk);rst=0;repeat(5)@(negedge clk);
 for(r=0;r<5;r=r+1)for(c=0;c<7;c=c+1)begin
  points[0+:21]={1'b1,10'((2*c+1)*1024/14),10'((2*r+1)*576/10)};commit();
  n=(4-r)*7+c;if(keys!==(35'd1<<n))$fatal(1,"mapping r=%0d c=%0d keys=%h",r,c,keys);
 end
 enable=1;points=0;commit();
 points[0+:21]={1'b1,10'd73,10'd288};commit();
 if(gate!=1 || target[31:0]<notes[14]-32 || target[31:0]>notes[14]+32)$fatal(1,"centre is not C4: %d",target[31:0]);
 p=target[31:0];points[0+:21]={1'b1,10'd73,10'd230};commit();
 if(target[31:0]<=p || target[31:0]>=2*p)$fatal(1,"vertical mid-row must be continuous, not an octave step");
 points[0+:21]={1'b1,10'd73,10'd172};commit();
 if(target[31:0]<2*p-64 || target[31:0]>2*p+64)$fatal(1,"moving up must raise one octave");
 points[0+:21]={1'b1,10'd73,10'd403};commit();
 if(target[31:0]<p/2-64 || target[31:0]>p/2+64)$fatal(1,"moving down must lower one octave");
 enable=0;repeat(5)@(negedge clk);enable=1;
 points[0+:21]={1'b1,10'd40,10'd288};commit();
 if(target[31:0]<notes[14]-32 || target[31:0]>notes[14]+32)$fatal(1,"off-centre onset not quantized");
 points[0+:21]={1'b1,10'd219,10'd288};commit();
 if(target[31:0]<notes[15]-32 || target[31:0]>notes[15]+32)$fatal(1,"off-centre anchor leaked into D4 landing");
 p=target[31:0];points[0+:21]={1'b1,10'd220,10'd288};commit();
 if(target[31:0]!=p)$fatal(1,"one-coordinate jitter was not held");
 points[0+:21]={1'b1,10'd229,10'd288};commit();
 if(target[31:0]<=p)$fatal(1,"deliberate small vibrato was swallowed");
 p=target[31:0];points[0+:21]={1'b1,10'd229,10'd289};commit();
 if(target[31:0]<p)$fatal(1,"single-pixel vertical jitter retuned downward");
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
   if(target[31:0]>p)$fatal(1,"downward edge gesture reversed r=%d y=%d",r,yy);
   p=target[31:0];
  end
  n=(3-r)*7;if(p<notes[n]-32 || p>notes[n]+32)$fatal(1,"edge glide did not land on next octave centre");
 end
 $display("Mapper maximum observed update latency: %0d clocks",max_cycles);
 $display("PASS natural35 mapping: all35 cells; C4 centre; upward/downward octave; five white-key rows");$finish;
end
endmodule
