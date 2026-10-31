module natural38_mix #(parameter SHIFT=6,GAIN=3,VEL_EN=0)(input clk,rst,valid,input[607:0]pcm,input[2:0]volume,output reg signed[15:0]out,output reg done,clip,input ce,input[37:0]gates,input[303:0]velocity);
reg[5:0]idx;reg[1:0]state;reg signed[21:0]sum;reg[4:0]vg;reg signed[31:0]product;reg finish;
reg[34:0]old_gate;reg[7:0]strike[0:34];integer i;
reg signed[15:0]sample_mul_q;reg signed[8:0]strike_mul_q;
wire signed[24:0]strike_product=sample_mul_q*strike_mul_q;
reg signed[15:0]scaled_sample;
wire signed[24:0]strike_rounded=strike_product+25'sd64-(strike_product[24]?25'sd1:25'sd0);
// One-hot selection removes the binary-index fanout into the DSP input.
// The selected sample and gain are still captured in the original state 1.
reg[34:0]voice_select;
reg signed[15:0]sample;
reg[7:0]selected_strike;
integer m;
always @*begin
 sample=0;selected_strike=0;
 for(m=0;m<35;m=m+1)begin
  sample=sample | (pcm[m*16+:16] & {16{voice_select[m]}});
  selected_strike=selected_strike | (strike[m] & {8{voice_select[m]}});
 end
end
wire signed[17:0]extra_sum=$signed({{2{pcm[575]}},pcm[575:560]})+
 $signed({{2{pcm[591]}},pcm[591:576]})+$signed({{2{pcm[607]}},pcm[607:592]});
wire signed[21:0]total=sum+scaled_sample;
wire signed[31:0]rounded=product+(32'sd1<<<(SHIFT+2))-(product[31]?32'sd1:32'sd0);
wire signed[31:0]scaled=rounded>>>(SHIFT+3);
always @(posedge clk)begin
 if(rst)begin idx<=0;voice_select<=1;state<=0;sum<=0;vg<=0;product<=0;finish<=0;done<=0;clip<=0;out<=0;old_gate<=0;sample_mul_q<=0;strike_mul_q<=0;scaled_sample<=0;for(i=0;i<35;i=i+1)strike[i]<=128;end
 else begin
  done<=0;finish<=0;
  if(ce)begin old_gate<=gates;for(i=0;i<35;i=i+1)if(gates[i]&&!old_gate[i])strike[i]<=velocity[i*8+:8]>128?128:velocity[i*8+:8];end
  case(state)
  0:if(valid)begin state<=1;idx<=0;voice_select<=1;sum<={{4{extra_sum[17]}},extra_sum};
   case(volume)0:vg<=0;1:vg<=1;2:vg<=2;3:vg<=4;4:vg<=8;5:vg<=14;6:vg<=18;7:vg<=24;endcase
  end
  1:begin sample_mul_q<=sample;strike_mul_q<=$signed({1'b0,VEL_EN?selected_strike:8'd128});state<=2;end
  2:begin scaled_sample<=strike_rounded[22:7];state<=3;end
  3:begin
   sum<=total;
   if(idx==34)begin product<=(GAIN==3?total+(total<<<1):total)*$signed({1'b0,vg});state<=0;finish<=1;end
   else begin idx<=idx+1'b1;voice_select<=voice_select<<1;state<=1;end
  end
  endcase
  if(finish)begin done<=1;clip<=0;
   if(scaled>32767)begin out<=16'sh7fff;clip<=1;end
   else if(scaled< -32768)begin out<=16'sh8000;clip<=1;end
   else out<=scaled[15:0];
  end
 end
end
endmodule
