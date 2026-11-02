// Offline guidance only. No output from this module enters an audio gate.
// Event: [19:0] absolute source ms, [40:20] held C3..B5, [61:41] attacks.
// Single shared synchronous read port; uploaded RAM is never reset.
module practice_engine #(parameter CLK_HZ=52500000, parameter CAPACITY=1024)(
 input clk,rst,input menu_block,input[20:0]actual,
 input cmd_valid,input[7:0]cmd,input[7:0]cmd_len,input[95:0]cmd_data,
 output reg status_changed,output[159:0]status,
 output reg active,paused,finished,output reg[1:0]song,
 output reg[7:0]bpm,output reg[19:0]elapsed,
 output reg[1:0]beat,output reg beat_flash,output reg[2:0]feedback,
 output reg[15:0]hits,misses,output[20:0]guide,output[20:0]expected,
 output reg[2:0]count_in,output reg uploaded_ready
);
 `include "src/natural35/practice_songs.vh"
 localparam MS_DIV=CLK_HZ/1000;
 reg[$clog2(MS_DIV+1)-1:0]ms_div;reg ms_tick;
 reg[63:0]uploaded[0:CAPACITY-1] /* synthesis syn_ramstyle="block_ram" */;
 // Builtins: active[15], pitch[14:11], absolute 10 ms ticks[10:0].
 // Lossless for generated monophonic songs; uploaded scores remain 64-bit.
 reg[15:0]builtins[0:127] /* synthesis syn_romstyle="block_rom" */;
 initial $readmemh("rom/practice_songs.hex",builtins);
 reg uploading;reg[7:0]token,error;reg[10:0]received,total;
 reg[7:0]source_bpm;reg[15:0]expected_crc,crc;
 reg[63:0]last_event,write_event;reg[3:0]crc_left;
 reg[13:0]upload_idle;reg[7:0]uploaded_bpm;
 reg[10:0]uploaded_count;
 function[15:0]crc16;input[15:0]c;input[7:0]d;integer i;reg[15:0]v;
 begin v=c^{d,8'd0};for(i=0;i<8;i=i+1)v=v[15]?(v<<1)^16'h1021:v<<1;crc16=v;end endfunction
 wire[63:0]incoming=cmd_data[87:24];
 wire[15:0]packet_index=cmd_data[23:8];
 wire[20:0]incoming_held=incoming[40:20],incoming_on=incoming[61:41];
 wire event_valid=incoming[63:62]==0 && (incoming_on & ~incoming_held)==0 &&
   (received==0 || incoming[19:0]>last_event[19:0]);
 wire[7:0]flags={2'd0,(count_in!=0),finished,uploading,uploaded_ready,paused,active};
 assign status={misses,hits,5'd0,feedback,6'd0,beat,4'd0,elapsed,error,token,
   5'd0,total,5'd0,received,8'd0,bpm,6'd0,song,flags,8'd1};
 reg upload_notice;
 always @(posedge clk)begin
  if(rst)begin ms_div<=0;ms_tick<=0;end
  else begin ms_tick<=0;if(ms_div==MS_DIV-1)begin ms_div<=0;ms_tick<=1;end else ms_div<=ms_div+1'b1;end
 end
 always @(posedge clk)begin
  if(rst)begin
   uploading<=0;uploaded_ready<=0;token<=0;error<=0;received<=0;total<=0;
   expected_crc<=0;crc<=16'hffff;last_event<=0;write_event<=0;crc_left<=0;
   upload_idle<=0;uploaded_bpm<=120;uploaded_count<=0;upload_notice<=0;
  end else begin
   upload_notice<=0;
   if(ms_tick && uploading)begin
    if(upload_idle==9999)begin uploading<=0;error<=7;upload_notice<=1;end
    else upload_idle<=upload_idle+1'b1;
   end
   if(crc_left!=0)begin
    crc<=crc16(crc,write_event[7:0]);write_event<=write_event>>8;crc_left<=crc_left-1'b1;
    if(crc_left==1)upload_notice<=1;
   end
   if(cmd_valid)begin
    case(cmd)
     8'h53:begin
      upload_notice<=1;
      if(active || crc_left!=0)error<=2;
      else if(cmd_len!=8 || cmd_data[7:0]!=1 || cmd_data[23:8]<2 || cmd_data[23:8]>CAPACITY ||
        cmd_data[39:24]<30 || cmd_data[39:24]>240)error<=1;
      else begin
       token<=cmd_data[63:56];total<=cmd_data[18:8];uploaded_bpm<=cmd_data[31:24];
       expected_crc<=cmd_data[55:40];received<=0;crc<=16'hffff;last_event<=0;
       uploading<=1;uploaded_ready<=0;upload_idle<=0;error<=0;
      end
     end
     8'h54:begin
      upload_notice<=1;
      if(!uploading || cmd_len!=11 || cmd_data[7:0]!=token)error<=1;
      else if(crc_left!=0)error<=2;
      else if(received!=0 && packet_index==received-1 && incoming==last_event)begin error<=0;upload_idle<=0;end
      else if(packet_index!=received || received>=total)error<=3;
      else if(!event_valid)error<=4;
      else begin
       uploaded[received[$clog2(CAPACITY)-1:0]]<=incoming;
       received<=received+1'b1;last_event<=incoming;write_event<=incoming;crc_left<=8;
       upload_idle<=0;error<=0;upload_notice<=0;
      end
     end
     8'h55:begin
      upload_notice<=1;
      if((!uploading && !uploaded_ready) || cmd_len!=1 || cmd_data[7:0]!=token)error<=1;
      else if(crc_left!=0)error<=2;
      else if(received!=total || last_event[61:20]!=0)error<=6;
      else if(crc!=expected_crc)error<=5;
      else begin uploaded_ready<=1;uploaded_count<=total;uploading<=0;error<=0;end
     end
     8'h56:if(cmd_len==1 && cmd_data[7:0]==token)begin uploading<=0;error<=0;upload_notice<=1;end
     8'h48:upload_notice<=1;
     default:;
    endcase
   end
  end
 end

 // Read arbitration: current event has priority; a second cursor scans ahead
 // over release-only events. Two cached events, one physical memory read port.
 reg[10:0]index,look_index,limit;reg[7:0]rom_base;
 reg current_valid,look_valid;reg[63:0]current_event,look_event;
 reg[10:0]read_index;reg read_look;reg[1:0]read_state;
 reg[63:0]ram_q;reg[15:0]rom_q;
 wire[6:0]rom_address=rom_base[6:0]+read_index[6:0];
 wire[20:0]rom_keys=rom_q[15]?(21'd1<<rom_q[14:11]):21'd0;
 wire[19:0]rom_time={rom_q[10:0],3'd0}+{rom_q[10:0],1'b0};
 wire[63:0]read_value=song==3?ram_q:{2'd0,rom_keys,rom_keys,rom_time};
 always @(posedge clk)begin
  ram_q<=uploaded[read_index[$clog2(CAPACITY)-1:0]];
  rom_q<=builtins[rom_address];
 end
 wire[19:0]event_time=current_event[19:0];
 wire[20:0]event_held=current_event[40:20],event_on=current_event[61:41];
 wire next_is_current=current_valid && event_on!=0;
 wire next_valid=next_is_current || look_valid;
 wire[19:0]next_time=next_is_current?event_time:look_event[19:0];
 wire[20:0]next_mask=next_is_current?event_on:look_event[61:41];
 reg[20:0]held,actual_q;reg[20:0]pending,early;
 // A pending strike lives at most 121 source milliseconds. Modulo-256
 // timestamps retain exact wraparound differences without 21 wide adders
 // and 42 wide absolute-time comparisons on the high-fanout timeline.
 reg[7:0]on_at[0:20];
 reg[7:0]judge_age;
 reg[20:0]expired,late_class;integer judge;
 reg[15:0]tempo_acc,beat_acc;reg[7:0]flash_left;reg[9:0]feedback_left;
 reg[6:0]blink;reg[15:0]real_ms;
 wire running=active && !paused && !menu_block;
 wire[20:0]rising=actual & ~actual_q;
 wire consume=running && count_in==0 && current_valid && elapsed>=event_time;
 wire[20:0]on_now=consume?event_on:21'd0;
 wire[20:0]on_hit=rising & on_now;
 always @*begin
  expired=0;late_class=0;
  for(judge=0;judge<21;judge=judge+1)begin
   judge_age=elapsed[7:0]-on_at[judge];
   expired[judge]=pending[judge] && judge_age>8'd120;
   late_class[judge]=pending[judge] && judge_age>8'd40;
  end
 end
 wire[20:0]late_hit=rising & pending & ~expired & ~on_hit;
 wire[20:0]early_hit=rising & next_mask & ~early & ~late_hit & ~on_hit;
 wire early_window=next_valid && next_time>elapsed && next_time-elapsed<=120 && count_in==0;
 function[5:0]pop;input[20:0]m;
 reg[2:0]g[0:6];reg[3:0]h0,h1,h2;reg[4:0]a,b;integer j;
 begin
  for(j=0;j<7;j=j+1)g[j]={2'd0,m[j*3]}+{2'd0,m[j*3+1]}+{2'd0,m[j*3+2]};
  h0={1'b0,g[0]}+{1'b0,g[1]};h1={1'b0,g[2]}+{1'b0,g[3]};h2={1'b0,g[4]}+{1'b0,g[5]};
  a={1'b0,h0}+{1'b0,h1};b={1'b0,h2}+{2'd0,g[6]};pop={1'b0,a}+{1'b0,b};
 end endfunction
 assign expected=running && count_in==0?held:21'd0;
 wire preview=next_valid && (count_in!=0 || next_time>=elapsed && next_time-elapsed<=500);
 assign guide=running?(expected | ((preview && blink[6])?next_mask:21'd0)):21'd0;
 wire[20:0]early_now=early_window?early_hit:21'd0;
 wire[20:0]miss_now=expired | (pending & on_now & ~late_hit);
 wire[20:0]hit_now=late_hit | early_now | on_hit;
 reg restart;integer di;
 // Separate event classification/popcount from the 16-bit score addition.
 // Counts commit one fabric clock later; LED and judgement timing is unchanged.
 reg[5:0]hit_increment,miss_increment;
 always @(posedge clk)begin
  if(rst || restart)begin hit_increment<=0;miss_increment<=0;end
  else if(running && count_in==0)begin
   hit_increment<=pop(hit_now);miss_increment<=pop(miss_now);
  end else begin hit_increment<=0;miss_increment<=0;end
 end
 always @(posedge clk)if(consume)for(di=0;di<21;di=di+1)if(event_on[di])begin
  on_at[di]<=event_time[7:0];
 end
 always @(posedge clk)begin
  if(rst)begin
   active<=0;paused<=0;finished<=0;song<=0;bpm<=120;source_bpm<=120;
   elapsed<=0;beat<=0;beat_flash<=0;feedback<=0;hits<=0;misses<=0;count_in<=0;
   index<=0;look_index<=0;limit<=SONG0_COUNT;rom_base<=0;
   current_valid<=0;look_valid<=0;current_event<=0;look_event<=0;read_index<=0;read_look<=0;read_state<=0;
   held<=0;actual_q<=0;pending<=0;early<=0;
   tempo_acc<=0;beat_acc<=0;flash_left<=0;feedback_left<=0;blink<=0;real_ms<=0;
   restart<=0;status_changed<=0;
  end else begin
   status_changed<=upload_notice;actual_q<=actual;restart<=0;
   if(hit_increment!=0)begin hits<=hits+hit_increment;status_changed<=1;end
   if(miss_increment!=0)begin misses<=misses+miss_increment;status_changed<=1;end
   if(ms_tick)begin
    blink<=blink+1'b1;
    if(feedback_left!=0)feedback_left<=feedback_left-1'b1;else feedback<=0;
    if(flash_left!=0)flash_left<=flash_left-1'b1;else beat_flash<=0;
    if(running)begin
     real_ms<=real_ms+1'b1;
     if(beat_acc+bpm>=60000)begin
      beat_acc<=beat_acc+bpm-60000;beat<=beat+1'b1;beat_flash<=1;flash_left<=90;
      if(count_in!=0)count_in<=count_in-1'b1;
      status_changed<=1;
     end else beat_acc<=beat_acc+bpm;
     if(count_in==0)tempo_acc<=tempo_acc+bpm;
    end
   end
   if(running && count_in==0 && tempo_acc>=source_bpm && !ms_tick)begin
    tempo_acc<=tempo_acc-source_bpm;
    if(elapsed!=20'hfffff)elapsed<=elapsed+1'b1;
   end
   if(active && !restart)begin
    case(read_state)
     0:if(!current_valid && index<limit)begin read_index<=index;read_look<=0;read_state<=1;end
       else if(!look_valid && look_index<limit)begin read_index<=look_index;read_look<=1;read_state<=1;end
     1:read_state<=2;
     2:begin
      read_state<=0;
      if(read_look)begin
       if(read_index>=index && read_value[61:41]!=0)begin look_event<=read_value;look_valid<=1;end
       look_index<=read_index+1'b1;
      end else begin current_event<=read_value;current_valid<=1;end
     end
    endcase
   end
   if(running && count_in==0)begin
    pending<=(pending & ~late_hit & ~miss_now) | (on_now & ~early & ~on_hit);
    early<=(consume && event_on!=0)?21'd0:(early | early_now);
    if(miss_now!=0)begin feedback<=4;feedback_left<=700;status_changed<=1;end
    if(hit_now!=0)begin
     feedback<=early_now!=0?2:(late_hit & late_class)!=0?3:1;
     feedback_left<=600;status_changed<=1;
    end
    if(current_valid && elapsed>=event_time)begin
     held<=event_held;index<=index+1'b1;current_valid<=0;
     if(look_valid && look_event[19:0]<=event_time)look_valid<=0;
     if(look_index<=index)look_index<=index+1'b1;
    end
    if(index>=limit && !current_valid && held==0 && pending==0)begin
     finished<=1;paused<=1;status_changed<=1;
    end
   end
   if(cmd_valid)begin
    case(cmd)
     8'h50:if(cmd_len==1)begin
      status_changed<=1;
      if(cmd_data[7:0]==0)begin active<=0;paused<=0;finished<=0;restart<=1;end
      else if(cmd_data[7:0]==2)paused<=1;
      else if(cmd_data[7:0]==1 && !uploading && (song!=3 || uploaded_ready))begin
       active<=1;paused<=0;
       if(!active || finished)begin restart<=1;finished<=0;count_in<=4;end
      end
     end
     8'h51:if(cmd_len==1 && cmd_data[7:0]<4 && !uploading && (cmd_data[7:0]!=3 || uploaded_ready))begin
      song<=cmd_data[1:0];active<=0;paused<=0;finished<=0;restart<=1;status_changed<=1;
      case(cmd_data[1:0])
       0:begin rom_base<=0;limit<=SONG0_COUNT;bpm<=120;source_bpm<=120;end
       1:begin rom_base<=SONG1_BASE;limit<=SONG1_COUNT;bpm<=120;source_bpm<=120;end
       2:begin rom_base<=SONG2_BASE;limit<=SONG2_COUNT;bpm<=120;source_bpm<=120;end
       3:begin rom_base<=0;limit<=uploaded_count;bpm<=uploaded_bpm;source_bpm<=uploaded_bpm;end
      endcase
     end
     8'h52:if(cmd_len==2 && cmd_data[15:0]>=30 && cmd_data[15:0]<=240)begin bpm<=cmd_data[7:0];status_changed<=1;end
     default:;
    endcase
   end
   if(restart)begin
    index<=0;look_index<=0;current_valid<=0;look_valid<=0;read_state<=0;
    elapsed<=0;tempo_acc<=0;beat_acc<=0;beat<=0;held<=0;pending<=0;early<=0;
    hits<=0;misses<=0;feedback<=0;feedback_left<=0;actual_q<=actual;
    if(!active)count_in<=0;
   end
  end
 end
endmodule
