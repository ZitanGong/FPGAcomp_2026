// Five-second simultaneous full-layout chord. No sequencer or voice-count proxy.
module key_test_controller #(parameter CLK_HZ=52500000,parameter DURATION_MS=5000)(
 input clk,rst,start,input[1:0]selection,
 output reg[1:0]mode,output reg[34:0]gate,
 output[63:0]status,output reg changed
);
 localparam DIV=CLK_HZ/1000;
 reg[$clog2(DIV+1)-1:0]divider;
 reg[12:0]remaining;reg[4:0]settle;
 wire ms_tick=divider==DIV-1;
 wire[7:0]count=mode==1?35:mode==2?28:mode==3?21:0;
 // version, capabilities(full keys + live XY), mode, remaining ms, count, phase, reserved
 assign status={8'd0,{6'd0,settle!=0,mode!=0},count,3'd0,remaining,{6'd0,mode},8'd3,8'd1};
 function[34:0]mask;input[1:0]m;begin
  case(m)1:mask=35'h7ffffffff;2:mask=35'h7ffffff80;3:mask=35'h00fffff80;default:mask=0;endcase
 end endfunction
 always @(posedge clk)begin
  if(rst)begin divider<=0;remaining<=0;settle<=0;mode<=0;gate<=0;changed<=0;end
  else begin
   divider<=ms_tick?0:divider+1'b1;changed<=0;
   if(ms_tick && mode!=0)begin
    if(settle!=0)begin
     settle<=settle-1'b1;
     if(settle==1)begin gate<=mask(mode);changed<=1;end
    end else if(remaining!=0)begin
     remaining<=remaining-1'b1;
     if(remaining==1)begin mode<=0;gate<=0;changed<=1;end
    end
   end
   if(start)begin
    mode<=selection;gate<=0;settle<=selection==0?0:20;
    remaining<=selection==0?0:DURATION_MS;changed<=1;divider<=0;
   end
  end
 end
endmodule
