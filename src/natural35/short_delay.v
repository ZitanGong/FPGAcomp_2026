// Shared delay before the room reverb in top_natural35.
// Signed 18-bit ring RAM; 16-bit PCM. Accept at t=0, output at t=6 clocks.
// Controls are sampled only at accepted input. Length/mode changes fade wet
// to zero, invalidate history, then fade in; old RAM is never emitted.
module short_delay #(parameter AW=14,parameter SLEW=64)(
 input clk,rst,in_valid,input signed[15:0]in_pcm,
 input enable,input[AW-1:0]delay_samples,input[15:0]feedback,wet,
 output reg signed[15:0]out_pcm,output reg out_valid,output busy,
 output reg overrun,output reg active,output reg[AW-1:0]active_delay,
 output reg[15:0]wet_current
);
 localparam DEPTH=1<<AW;
 reg signed[17:0]mem[0:DEPTH-1] /* synthesis syn_ramstyle="block_ram" */;
 reg[AW-1:0]wr,rd;reg[AW:0]filled;reg rd_valid;
 reg[3:0]state;reg signed[15:0]dry;
 reg signed[17:0]tap;reg[15:0]fb_q,wet_q,feedback_current;
 reg signed[34:0]fb_product;
 reg signed[18:0]write_sum;
 reg signed[35:0]wet_product;
 reg signed[19:0]mix_sum;
 reg[15:0]target_wet_q,target_fb_q;reg clear_wet_q;
 wire[AW-1:0]wanted_delay=delay_samples==0 ? 1 : delay_samples;
 wire change=enable!=active || wanted_delay!=active_delay;
 // Do not fade toward an invalid tap during RAM warmup: it would attenuate
 // dry, then jump abruptly when the first valid delayed sample appears.
 wire[15:0]target_wet=enable&&!change&&filled>=active_delay ? (wet>32768?16'd32768:wet) : 16'd0;
 wire[15:0]next_wet=wet_current<target_wet_q ?
    (target_wet_q-wet_current>SLEW ? wet_current+SLEW:target_wet_q):
    (wet_current-target_wet_q>SLEW ? wet_current-SLEW:target_wet_q);
 wire[15:0]target_fb=feedback>24576 ? 16'd24576:feedback;
 wire[15:0]next_fb=feedback_current<target_fb_q ?
    (target_fb_q-feedback_current>SLEW ? feedback_current+SLEW:target_fb_q):
    (feedback_current-target_fb_q>SLEW ? feedback_current-SLEW:target_fb_q);
 wire signed[18:0]difference=$signed({tap[17],tap})-$signed({{3{dry[15]}},dry});
 assign busy=state!=0;
 function signed[18:0]trunc_fb;input signed[34:0]v;
 begin trunc_fb=v<0 ? -((-v)>>>15) : v>>>15;end endfunction
 function signed[19:0]trunc_wet;input signed[35:0]v;
 begin trunc_wet=v<0 ? -((-v)>>>15) : v>>>15;end endfunction
 function signed[17:0]sat18;input signed[18:0]v;
 begin sat18=v>131071 ? 18'sd131071 : v< -131072 ? -18'sd131072:v[17:0];end endfunction
 function signed[15:0]sat16;input signed[19:0]v;
 begin sat16=v>32767 ? 16'sd32767 : v< -32768 ? -16'sd32768:v[15:0];end endfunction
 always @(posedge clk)begin
  if(rst)begin
   wr<=0;rd<=0;filled<=0;rd_valid<=0;state<=0;dry<=0;tap<=0;
   fb_q<=0;wet_q<=0;feedback_current<=0;fb_product<=0;write_sum<=0;wet_product<=0;mix_sum<=0;
   out_pcm<=0;out_valid<=0;overrun<=0;active<=0;active_delay<=1;wet_current<=0;
   target_wet_q<=0;target_fb_q<=0;clear_wet_q<=0;
  end else begin
   out_valid<=0;if(in_valid&&busy)overrun<=1;
   case(state)
    0:if(in_valid)begin
     dry<=in_pcm;target_wet_q<=target_wet;target_fb_q<=target_fb;
     clear_wet_q<=change&&wet_current==0;
     rd<=wr-active_delay;rd_valid<=filled>=active_delay && active;
     if(change&&wet_current==0)begin
      active<=enable;active_delay<=wanted_delay;wr<=0;filled<=0;
      rd_valid<=0;
     end
     state<=1;
    end
    1:begin
     tap<=rd_valid ? mem[rd]:18'sd0;
     fb_q<=next_fb;feedback_current<=next_fb;
     wet_current<=clear_wet_q?16'd0:next_wet;wet_q<=clear_wet_q?16'd0:next_wet;
     state<=2;
    end
    2:begin fb_product<=tap*$signed({1'b0,fb_q});state<=3;end
    3:begin write_sum<=$signed({{3{dry[15]}},dry})+trunc_fb(fb_product);state<=4;end
    4:begin
     if(active)begin mem[wr]<=sat18(write_sum);wr<=wr+1'b1;if(filled<DEPTH)filled<=filled+1'b1;end
     wet_product<=difference*$signed({1'b0,wet_q});state<=5;
    end
    5:begin mix_sum<=$signed({{4{dry[15]}},dry})+trunc_wet(wet_product);state<=6;end
    6:begin out_pcm<=sat16(mix_sum);out_valid<=1;state<=0;end
    default:state<=0;
   endcase
  end
 end
endmodule
