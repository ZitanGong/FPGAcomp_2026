// Read the same parameter bank used by BLE/audio. Three-stage display-only
// conversion to milliseconds/percent/cents; no division on audio or pixels.
module menu_value(input clk,rst,input[2:0]category,item,input[5:0]note,
 input[1:0]timbre,layout,input[2:0]volume,input expression,enabled,
 input[15:0]a,d,s,r,input signed[15:0]bend,note_cents,
 input fx_enable,input[13:0]delay_n,input[15:0]feedback,fx_wet,
 input rv_enable,input[15:0]rv_wet,input[1:0]decay,damping,
 input[1:0]test_mode,output reg[15:0]value);
 reg[15:0]inverse[0:511] /* synthesis syn_romstyle="block_rom" */;
 initial $readmemh("rom/bend_display.hex",inverse);
 wire[15:0]bend_offset=bend+16'd4096;reg[15:0]bend_display;
 reg[15:0]raw,raw_q,raw_qq;reg[1:0]format,format_q,format_qq;
 reg[26:0]product;wire[10:0]scale=format_q==1?11'd1278:11'd100;
 always @*begin
  raw=0;format=0;
  case(category)
   0:case(item)0:raw=timbre;1:raw=volume;default:raw=expression;endcase
   1:begin
    format=1;
    case(item)0,1:raw=a;2:raw=d;3:begin raw=s;format=2;end 4:raw=r;default:begin raw=enabled;format=0;end endcase
   end
   2:case(item)0:raw=note+1'b1;1:raw=note_cents;default:raw=bend_display;endcase
   3:case(item)
    0:raw=fx_enable;1:begin raw=delay_n;format=1;end
    2:begin raw=feedback;format=3;end 3:begin raw=fx_wet;format=3;end
    4:raw=rv_enable;5:begin raw=rv_wet;format=3;end 6:raw=decay;7:raw=damping;
   endcase
   4:raw=item==0?{14'd0,layout}:item==2?(test_mode==3?0:test_mode==2?1:test_mode==1?2:3):{15'd0,expression};
   5:raw=item;
  endcase
 end
 always @(posedge clk)begin
  bend_display<=inverse[bend_offset[12:4]];
  raw_q<=raw;format_q<=format;raw_qq<=raw_q;format_qq<=format_q;
  product<=raw_q*scale+(format_q==3?27'd16384:27'd32768);
  value<=format_qq==0?raw_qq:format_qq==3?product[26:15]:product[26:16];
  if(rst)begin value<=0;raw_q<=0;raw_qq<=0;format_q<=0;format_qq<=0;product<=0;end
 end
endmodule
