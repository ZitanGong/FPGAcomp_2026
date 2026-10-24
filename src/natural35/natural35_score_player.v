// Offline note-on/off scheduling only: never recorded PCM or audio samples.
// ROM [63:44] absolute ms [43:38] note-on ID(63=off) [37:0] held mask.
module natural35_score_player #(parameter EVENTS=2019,DEPTH=2048)(
 input clk,rst,ce,run,output reg[37:0]gate,output reg[19:0]elapsed_ms,output reg done);
 reg[63:0]mem[0:DEPTH-1];
 initial $readmemh("rom/song_normal_full.hex",mem);
 reg[$clog2(DEPTH+1)-1:0]idx;
 reg[63:0]ev;always @(posedge clk)ev<=mem[idx[$clog2(DEPTH)-1:0]];
 reg[1:0]wait_rom;
 reg[20:0]ms_acc;
 reg[37:0]retrigger,held;
 wire[5:0]note=ev[43:38];
 always @(posedge clk)begin
  if(rst || !run)begin
   idx<=0;wait_rom<=2;elapsed_ms<=0;ms_acc<=0;gate<=0;done<=0;retrigger<=0;held<=0;
  end else begin
   if(ce)begin
    // Exact 51269.53125 samples/s; scale32 avoids accumulating tempo drift.
    if(ms_acc+21'd32000>=21'd1640625)begin
     ms_acc<=ms_acc+21'd32000-21'd1640625;elapsed_ms<=elapsed_ms+1'b1;
    end else ms_acc<=ms_acc+21'd32000;
    gate<=held & ~retrigger;
    retrigger<=0;
   end
   if(wait_rom!=0)wait_rom<=wait_rom-1'b1;
   else if(idx<EVENTS && elapsed_ms>=ev[63:44])begin
    idx<=idx+1'b1;wait_rom<=2;
    held<=ev[37:0];
    if(note<38 && gate[note])retrigger[note]<=1;
   end
   done<=idx>=EVENTS && held==0 && gate==0 && retrigger==0;
  end
 end
endmodule
