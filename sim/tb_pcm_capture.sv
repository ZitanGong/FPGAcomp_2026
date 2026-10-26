`timescale 1ns/1ps
module tb_pcm_capture;
reg ac=0,pc=0,ar=1,pr=1,iv=0,commit=0;
always #9.5 ac=~ac;always #6.667 pc=~pc;
reg signed[15:0]pcm=0;
reg[8:0]addr=0;
wire signed[15:0]q;wire ready;wire[3:0]shift;
pcm_capture dut(ac,ar,pcm,iv,pc,pr,commit,addr,q,ready,shift);
integer seq=0,div=0,mode=0,f,i,frames=0;
always @(negedge ac)begin
 if(ar)begin iv=0;div=0;end
 else begin
  iv=div==0;div=(div+1)%32;
  if(iv)begin
   case(mode)
    0:pcm=(seq%60-30)*1000;
    1:pcm=0;
    2:pcm=-32768;
    default:pcm=seq[0]?1000:-1000;
   endcase
   seq=seq+1;
  end
 end
end
reg signed[15:0]expected[0:511];integer used=0,j,timeout;
task frame(input integer kind);
 begin
  timeout=0;
  while(!dut.full)begin @(negedge pc);timeout=timeout+1;if(timeout>60000)$fatal(1,"capture stalled");end
  if(ready)begin
   addr=17;repeat(3)@(negedge pc);
   if(q!==expected[17])$fatal(1,"front changed before commit");
  end
  commit=1;@(negedge pc);commit=0;frames=frames+1;
  for(j=0;j<512;j=j+1)begin
   addr=j;@(negedge pc);expected[j]=q;
   if(^q===1'bx)$fatal(1,"unknown buffer data");
   if(kind==0)begin
    if(j==0 && q!=0)$fatal(1,"zero trigger not aligned %d",q);
    if(q!==$signed(((j%60)<30?(j%60):((j%60)-60))*1000))$fatal(1,"ramp sample %0d %0d",j,q);
   end
   if(kind==1 && q!=0)$fatal(1,"silence retained old waveform");
   if(kind==2 && q!=-32768)$fatal(1,"DC sample %0d",q);
  end
  if(kind==0 && shift!=9)$fatal(1,"ramp gain");
  if(kind==1 && shift!=4)$fatal(1,"silence gain");
  if(kind==2 && shift!=9)$fatal(1,"negative full scale gain");
 end
endtask
initial begin
 repeat(8)@(negedge pc);ar=0;pr=0;
 frame(0);frame(0);
 // The source continues while the display resets independently.
 pr=1;repeat(8)@(negedge pc);pr=0;
 if(ready)$fatal(1,"display reset did not invalidate front");
 frame(0);
 mode=1;frame(-1);frame(1);frame(1);
 mode=2;frame(-1);frame(2);
 mode=3;frame(-1);frame(-1);
 $display("PASS PCM capture: %0d snapshots, asynchronous clocks, consecutive samples, trigger, no tearing, silence/DC timeout, pixel reset",frames);
 $finish;
end
initial begin #15000000;$fatal(1,"timeout");end
endmodule
