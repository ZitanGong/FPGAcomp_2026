// One exact divider services envelope ramps between sample enables.
// 35 concurrent requests finish in < 800 clocks of the 1024-clock frame.
// Quotients/remainders remain per voice; no audio samples are interleaved.
module natural35_divbank(input clk,rst,input[34:0]request,
 input[559:0]numerators,denominators,output reg[559:0]quotients,remainders,
 output reg overrun,input ce);
reg[34:0]pending;reg[5:0]idx;reg[1:0]state;
reg go;reg[15:0]num,den;wire[15:0]quo,rem;wire busy,done;
div16 divider(clk,rst,go,num,den,quo,rem,busy,done);
always @(posedge clk)begin
 if(rst)begin pending<=0;idx<=0;state<=0;go<=0;num<=0;den<=1;quotients<=0;remainders<=0;overrun<=0;end
 else begin
  pending<=pending|request;go<=0;
  if(ce && (|pending || state!=0))overrun<=1;
  case(state)
   0:if(pending[idx])begin
    pending[idx]<=request[idx];num<=numerators[idx*16+:16];den<=denominators[idx*16+:16];state<=1;
   end else idx<=idx==34?0:idx+1'b1;
   1:begin go<=1;state<=2;end
   2:if(done)begin quotients[idx*16+:16]<=quo;remainders[idx*16+:16]<=rem;state<=0;idx<=idx==34?0:idx+1'b1;end
   default:state<=0;
  endcase
 end
end
endmodule
