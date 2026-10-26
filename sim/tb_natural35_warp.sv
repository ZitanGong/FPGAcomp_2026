`timescale 1ns/1ps
module tb_natural35_warp;
reg clk=0,rst=1,enable=0,update=0;always #10 clk=~clk;
reg[209:0]points=0;
wire done,busy,overrun;wire[3:0]gate;
natural35_expression e(.clk(clk),.rst(rst),.enable(enable),.ce(1'b0),.update(update),
 .points(points),.track_velocity({10{8'd128}}),.layout(2'd1),.done(done),.busy(busy),.overrun(overrun),.gate(gate),
 .target(),.velocity(),.display_keys(),.voice_notes());
reg[10:0]xp[0:1023];
integer t,x0,y0,x1,y1,y2,col,row,cx,cy,before_x,after_x,expected,a,cycles,max_cycles=0;
function integer semi(input integer c);begin case(c)0:semi=0;1:semi=2;2:semi=4;3:semi=5;4:semi=7;5:semi=9;default:semi=11;endcase end endfunction
function integer xval(input integer x);begin xval=xp[x]-128;if(xval<0)xval=0;if(xval>1408)xval=1408;end endfunction
function integer warp(input integer v,v0,centre,prev_step,next_step,limit);integer q;begin
 if(v<=centre-prev_step || v>=centre+next_step)q=v;
 else if(v>=v0)q=centre+(v-v0)*next_step/(centre+next_step-v0);
 else q=centre-(v0-v)*prev_step/(v0-centre+prev_step);
 warp=q<0?0:q>limit?limit:q;
end endfunction
task commit(input integer x,y);begin
 @(negedge clk);points=0;points[0+:21]={1'b1,10'(x),10'(y)};
 update=1;@(negedge clk);update=0;cycles=0;
 while(!done && cycles<500)begin @(negedge clk);cycles=cycles+1;end
 if(!done || overrun || gate!==1)$fatal(1,"warp deadline/gate failure trial%0d cycles%0d",t,cycles);
 if(cycles>max_cycles)max_cycles=cycles;
 @(negedge clk);
end endtask
initial begin
 $readmemh("rom/expression_position_v19.hex",xp);
 repeat(4)@(negedge clk);rst=0;
 for(t=0;t<2000;t=t+1)begin
  enable=0;repeat(3)@(negedge clk);enable=1;
  x0=$urandom_range(1023,0);y0=$urandom_range(575,0);x1=$urandom_range(1023,0);y1=$urandom_range(575,0);
  commit(x0,y0);commit(x1,y1);
  col=x0*7/1024;row=y0<116?0:y0<231?1:y0<346?2:y0<461?3:4;
  cx=semi(col)*128;cy=(4-row)*1536;
  before_x=(col==0 || col==3)?128:256;after_x=(col==2 || col==6)?128:256;
  a=warp(xval(x1),xval(x0),cx,before_x,after_x,1408);
  expected=a+cy;
  if($signed(e.desired_q)!=expected)$fatal(1,"warp mismatch trial%0d (%0d,%0d)->(%0d,%0d) got%0d expected%0d",t,x0,y0,x1,y1,$signed(e.desired_q),expected);
  y2=$urandom_range(575,0);commit(x1,y2);
  if($signed(e.desired_q)!=expected || e.new_voice!=0)$fatal(1,"Y-only movement changed held X/onset octave trial%0d y=%0d",t,y2);
 end
 $display("PASS natural35 warp:2000 randomized X mappings plus2000 Y-only moves equal independent integer oracle; max latency%0d clocks",max_cycles);$finish;
end
initial begin #100000000;$fatal(1,"warp timeout");end
endmodule
