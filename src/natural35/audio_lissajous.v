// Mono phase portrait: final PCM versus the same PCM delayed by 16 samples.
// Two 256x128 one-bit banks. A published bank is immutable until vertical commit.
module audio_lissajous #(parameter POINTS=1024,parameter AUTO_GAIN=1)(
 input audio_clk,audio_rst,input signed[15:0]pcm,input valid,
 input pixel_clk,pixel_rst,frame_commit,input[7:0]read_x,input[6:0]read_y,
 output reg ink,output reg visible
);
 reg bitmap[0:65535] /* synthesis syn_ramstyle="block_ram" */;
 reg[7:0]history[0:15];reg[3:0]history_at;reg[4:0]history_filled;
 reg[1:0]state;reg[14:0]clear_at;reg[10:0]points;
 reg write_bank,published_bank,request;
 reg ack,ack1,ack2,req1,req2,front_bank;
 reg[15:0]read_address;reg pixel_valid_q;
 // Gain is fixed within each bank; quiet frames expand without changing PCM.
 reg[3:0]gain_shift;reg[15:0]peak;
 wire[15:0]absolute_pcm=pcm[15]?-pcm:pcm;
 wire signed[16:0]coordinate=($signed({pcm[15],pcm})>>>gain_shift)+17'sd128;
 wire[7:0]sample=coordinate>255?8'd255:coordinate<0?8'd0:coordinate[7:0];
 wire[7:0]old_sample=history[history_at];
 wire write_enable=state==0 || (state==1 && valid && history_filled==16);
 wire[15:0]write_address=state==0?{write_bank,clear_at}:{write_bank,old_sample[7:1],sample};
 always @(posedge audio_clk)if(write_enable && !audio_rst)bitmap[write_address]<=state!=0;
 always @(posedge pixel_clk)begin
  read_address<={front_bank,read_y,read_x};
  ink<=bitmap[read_address] && pixel_valid_q;
  pixel_valid_q<=visible;
  req1<=request;req2<=req1;
  if(pixel_rst)begin req1<=0;req2<=0;ack<=0;front_bank<=0;visible<=0;pixel_valid_q<=0;ink<=0;end
  else if(frame_commit && req2!=ack)begin
   front_bank<=published_bank;ack<=req2;visible<=1;
  end
 end
 always @(posedge audio_clk)begin
  ack1<=ack;ack2<=ack1;
  if(audio_rst)begin
   ack1<=0;ack2<=0;history_at<=0;history_filled<=0;
   state<=0;clear_at<=0;points<=0;write_bank<=1;published_bank<=0;request<=0;gain_shift<=7;peak<=0;
  end else begin
   if(valid)begin
    history[history_at]<=sample;history_at<=history_at+1'b1;
    if(history_filled!=16)history_filled<=history_filled+1'b1;
   end
   case(state)
    0:if(clear_at==32767)begin state<=1;points<=0;clear_at<=0;peak<=0;end else clear_at<=clear_at+1'b1;
    1:if(valid && history_filled==16)begin
     if(absolute_pcm>peak)peak<=absolute_pcm;
     if(points==POINTS-1)begin
      state<=2;published_bank<=write_bank;request<=~request;
      if(AUTO_GAIN)gain_shift<=peak<128?7:peak<512?2:peak<1024?3:peak<2048?4:peak<4096?5:peak<8192?6:peak<16384?7:8;
     end
     else points<=points+1'b1;
    end
    2:if(ack2==request)begin write_bank<=~write_bank;state<=0;clear_at<=0;end
    default:state<=0;
   endcase
  end
 end
endmodule
