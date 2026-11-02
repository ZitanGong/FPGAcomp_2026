// On-demand, coherent 64-pair PCM snapshots, at most 8 Hz. No fabricated motion.
// Four 32-byte chunks share one sequence. Data remains frozen until consumed.
module audio_xy_telemetry #(parameter CLK_HZ=52500000)(
 input clk,rst,input signed[15:0]pcm,input valid,
 input subscribe,input enabled,input take,
 input[6:0]address,output reg[7:0]data,
 output reg ready,output reg[7:0]frame_seq
);
 reg[7:0]memory[0:127] /* synthesis syn_ramstyle="block_ram" */;
 reg[7:0]history[0:15];reg[3:0]history_at;reg[4:0]filled;
 reg[26:0]lease;reg[22:0]period;reg[2:0]state;
 reg[1:0]decimate;reg[5:0]point;reg[7:0]saved_y;
 wire[7:0]sample=pcm>16383?8'd255:pcm< -16384?8'd0:(pcm[14:7]^8'h80);
 always @(posedge clk)data<=memory[address];
 always @(posedge clk)begin
  if(rst)begin
   lease<=0;period<=0;state<=0;decimate<=0;point<=0;ready<=0;frame_seq<=0;
   history_at<=0;filled<=0;saved_y<=128;
  end else begin
   if(lease!=0)lease<=lease-1'b1;
   if(period!=0)period<=period-1'b1;
   if(valid)begin
    history[history_at]<=sample;history_at<=history_at+1'b1;
    if(filled!=16)filled<=filled+1'b1;
   end
   if(take)begin ready<=0;state<=0;end
   case(state)
    0:if(lease!=0 && period==0 && !ready && filled==16)begin
     state<=1;point<=0;decimate<=0;period<=CLK_HZ/8-1;
    end
    1:if(valid)begin
     decimate<=decimate+1'b1;
     if(decimate==0)begin
      memory[{point,1'b0}]<=sample;saved_y<=history[history_at];state<=2;
     end
    end
    2:begin
     memory[{point,1'b1}]<=saved_y;
     if(point==63)begin state<=3;ready<=1;frame_seq<=frame_seq+1'b1;end
     else begin point<=point+1'b1;state<=1;end
    end
    default:;
   endcase
   if(subscribe)begin
    lease<=enabled?CLK_HZ*2:0;
    if(!enabled && !ready)state<=0;
   end
  end
 end
endmodule
