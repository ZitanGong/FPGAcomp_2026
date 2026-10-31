// 1024-column envelope lookup, one small RAM rather than a video framebuffer.
// Integer DDA: additions/subtractions only. A complete refresh takes < 2300
// clocks, well before the graph's first visible line after frame snapshot.
module envelope_plot(input clk,rst,input[15:0]a,d,s,r,input[9:0]column,
 output reg[9:0]ordinate);
 reg[9:0]line_y[0:1023] /* synthesis syn_ramstyle="block_ram" */;
 reg[63:0]applied;reg[1:0]state;reg[2:0]segment;
 reg[9:0]px,py,ex,ey,dx,dy;reg[10:0]error;reg rising;
 reg[7:0]aa,dd,ss,rr;
 wire[10:0]next_error=error+{1'b0,dy};
 always @(posedge clk)begin
  ordinate<=line_y[column];
  if(rst)begin applied<=64'hffffffffffffffff;state<=0;segment<=0;px<=0;py<=560;ex<=0;ey<=304;dx<=0;dy<=256;error<=0;rising<=0;aa<=0;dd<=0;ss<=0;rr<=0;end
  else case(state)
   0:if(applied!={a,d,s,r})begin
    applied<={a,d,s,r};aa<=a[15:8];dd<=d[15:8];ss<=s[15:8];rr<=r[15:8];
    px<=0;py<=a[15:8]==0?304:560;ex<=a[15:8];ey<=304;dx<=a[15:8];dy<=256;
    rising<=0;error<=0;segment<=0;state<=1;
   end
   1:begin
    line_y[px]<=py;
    if(px==ex)begin
     error<=0;py<=ey;
     case(segment)
      0:begin ex<=256+dd;ey<=560-ss;dx<=256+dd-ex;dy<=256-ss;rising<=1;segment<=1;end
      1:begin ex<=640;dx<=640-ex;dy<=0;segment<=2;end
      2:begin ex<=768+rr;ey<=560;dx<=768+rr-ex;dy<=ss;rising<=1;segment<=3;end
      3:begin ex<=1023;dx<=1023-ex;dy<=0;segment<=4;end
      default:state<=0;
     endcase
    end else begin error<=next_error;state<=2;end
   end
   2:if(error>=dx && dx!=0)begin error<=error-dx;py<=rising?py+1'b1:py-1'b1;end
     else begin px<=px+1'b1;state<=1;end
   default:state<=0;
  endcase
 end
endmodule
