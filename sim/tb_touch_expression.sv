`timescale 1ns/1ps
module tb_touch_expression;
reg clk=0,rst=1,en=0,ce=0,update=0;
always #10 clk=~clk;
reg [209:0] points=0;
reg [79:0] velocities={10{8'd128}};
wire [3:0] gate;wire [127:0] target;wire [31:0] gain;
wire busy,done,overrun;
touch_expression dut(clk,rst,en,ce,update,points,velocities,gate,target,gain,busy,done,overrun);
integer cycles=0,rises=0,x,k,a,frames=0;reg [3:0] last_gate=0;
reg [31:0] held,previous;
always @(posedge clk)begin
 #1;
 if(!rst && en)begin
  if(overrun)$fatal(1,"unexpected mapper overrun");
  if(gate[0] && !last_gate[0])rises=rises+1;
 end
 last_gate=gate;
end
task tick;begin @(negedge clk);ce=1;@(negedge clk);ce=0;end endtask
task finger(input integer id,input integer px,input integer py,input integer v);
 begin points[id*21 +: 21]={1'b1,10'(px),10'(py)};velocities[id*8 +: 8]=v;end
endtask
task commit;
begin
 @(negedge clk);update=1;@(negedge clk);update=0;cycles=0;
 while(!done && cycles<100)begin @(negedge clk);cycles=cycles+1;end
 if(!done || cycles>48)$fatal(1,"mapper exceeded bound: %0d clocks",cycles);
 frames=frames+1;@(negedge clk);
end endtask
initial begin
 repeat(3)@(negedge clk);rst=0;en=1;
 // The real track allocator often starts at ID9, not ID0.
 finger(9,219,250,64);commit();tick();
 if(gate!==1 || gain[7:0]!==64)$fatal(1,"first track ID/onset gain failed");
 held=target[31:0];if(held<24000000 || held>25000000)$fatal(1,"D4 onset not in expected range: %d",held);
 finger(8,73,80,96);commit();tick();
 if(gate!==3 || target[31:0]!==held || gain[15:8]!==96)$fatal(1,"independent second voice failed");
 previous=0;
 for(x=0;x<1024;x=x+1)begin
  finger(9,x,250,32+x%97);commit();tick();
  if(target[31:0]<previous)$fatal(1,"non-monotone glide at x=%d",x);
  if(gate!==3 || target[63:32]!==dut.octave_rom[0])$fatal(1,"glide affected other finger");
  previous=target[31:0];
  $display("SWEEP %0d %0d",x,target[31:0]);
 end
 finger(9,219,250,64);commit();tick();
 if(target[31:0]!==held || rises!=1)$fatal(1,"slide returned off pitch or retriggered");
 // Both signs of a small gesture must survive; there is no hard pitch quantizer.
 finger(9,215,250,64);commit();if(target[31:0]>=held)$fatal(1,"negative vibrato lost");
 finger(9,223,250,64);commit();if(target[31:0]<=held)$fatal(1,"positive vibrato lost");
 finger(9,219,500,64);commit();if(target[31:0]!==held)$fatal(1,"vertical row crossing changed octave");
 finger(0,365,420,90);finger(1,512,420,110);finger(2,658,420,100);commit();tick();
 if(gate!==15 || dut.used[2])$fatal(1,"four voice capacity/held-note protection failed");
 held=target[31:0];points[9*21+20]=0;commit();
 if(gate!==14 || target[31:0]!==held)$fatal(1,"release retuned tail or stole live slot");
 tick();commit();tick();
 if(gate!==15 || dut.track[0]!==2 || rises!=2)$fatal(1,"slot reuse did not retrigger after a real low CE");
 // Off-centre anchors exercise fractional octave boundaries and both clamps.
 for(a=0;a<4;a=a+1)begin
  en=0;@(negedge clk);@(negedge clk);en=1;points=0;
  finger(9,a<2 ? 100 : 900,a==0 ? 250 : a==3 ? 420 : 80,64);commit();tick();
  for(x=0;x<1024;x=x+17)begin
   finger(9,x,a==0 ? 250 : a==3 ? 420 : 80,64);commit();tick();
   $display("WRAP %0d %0d %0d",a,x,target[31:0]);
  end
  finger(9,1023,a==0 ? 250 : a==3 ? 420 : 80,64);commit();tick();
  $display("WRAP %0d 1023 %0d",a,target[31:0]);
 end
 // Middle-octave end keys need both signs of vibrato too: no flat zone.
 for(a=0;a<2;a=a+1)begin
  en=0;@(negedge clk);@(negedge clk);en=1;points=0;
  finger(9,a==0 ? 73 : 950,250,64);commit();tick();held=target[31:0];
  finger(9,(a==0 ? 73 : 950)-4,250,64);commit();tick();
  if(target[31:0]>=held)$fatal(1,"left vibrato dead zone at edge key=%0d",a);
  finger(9,(a==0 ? 73 : 950)+4,250,64);commit();tick();
  if(target[31:0]<=held)$fatal(1,"right vibrato dead zone at edge key=%0d",a);
 end
 en=0;@(negedge clk);@(negedge clk);if(gate!==0)$fatal(1,"disable stuck notes");
 en=1;points=0;commit();if(gate!==0)$fatal(1,"empty input sounded");
 rst=1;@(negedge clk);@(negedge clk);rst=0;commit();
 $display("PASS expression: %0d frames, all 1024 X positions, independent four voices, legato/vibrato, anchored octave, capacity, real-CE reuse, reset",frames);
 $finish;
end
initial begin #5000000;$fatal(1,"unit timeout");end
endmodule
