// Eight pixel clocks, matching the existing HDMI color and sync pipelines.
// Numbers 01..35 are natural notes C2..B6. Lowest is bottom left.
module natural35_grid_hdmi #(parameter COMPACT=0)(input clk,rst,input[13:0]x,y,input[1:0]layout,
 input[34:0]keys,output[23:0]color,output region);
 reg[9:0]rx,ry;reg[7:0]vp;
 reg[3:0]col,row;reg[6:0]lx,ly;reg[5:0]note;
 reg[6:0]lx3,ly3;reg edge3,on3,black3;
 reg[23:0]colors[6:8],fg5,bg5;
 reg[14:0]glyph4;reg[3:0]gx4,gy4;reg bounds4,edge4,on4,black4,ink5;integer i;
 // IDs are absolute natural-note indices, independent of viewport size.
 wire[5:0]n=(layout==3?6'd21:6'd28)-({row,3'd0}-row)+col;
 wire[3:0]cn=rx<80?0:rx<160?1:rx<240?2:rx<320?3:rx<400?4:rx<480?5:6;
 wire[3:0]rn=layout==3?(ry<94?0:ry<187?1:2):
     layout==2?(ry<70?0:ry<140?1:ry<210?2:3):
     (ry<56?0:ry<112?1:ry<168?2:ry<224?3:4);
 wire[9:0]cx={6'd0,cn},cy={6'd0,rn};
 wire[9:0]xb=(cx<<6)+(cx<<4);
 wire[9:0]yb=layout==3?(rn==0?0:rn==1?94:187):
     layout==2?((cy<<6)+(cy<<2)+(cy<<1)):((cy<<5)+(cy<<4)+(cy<<3));
 wire[3:0]pc=n>=24?n-24:n>=12?n-12:n;
 function[14:0]digit;input[3:0]v;begin case(v)
  0:digit=15'b111101101101111;1:digit=15'b010110010010111;
  2:digit=15'b111001111100111;3:digit=15'b111001111001111;
  4:digit=15'b101101111001001;5:digit=15'b111100111001111;
  6:digit=15'b111100111101111;7:digit=15'b111001010010010;
  8:digit=15'b111101111101111;9:digit=15'b111101111001111;
  default:digit=0;endcase end endfunction
 wire[3:0]tens=note>=29?3:note>=19?2:note>=9?1:0;
 wire[5:0]ten_value=({2'd0,tens}<<3)+({2'd0,tens}<<1);
 wire[3:0]ones=note+6'd1-ten_value;
 wire[3:0]number_digit=lx3<18?tens:ones;
 wire[14:0]glyph=digit(number_digit);
 wire[3:0]gx=lx3<18?(lx3-10)>>1:(lx3-18)>>1;
 wire[3:0]gy=(ly3-18)>>(COMPACT?2:1);
 wire ink=ly3>=18 && ly3<28 && lx3>=10 && lx3<24 && gx<3 && glyph[14-(gy*3+gx)];
 always @(posedge clk)begin
  if(rst)begin
   rx<=0;ry<=0;vp<=0;col<=0;row<=0;lx<=0;ly<=0;note<=0;lx3<=0;ly3<=0;
   edge3<=0;on3<=0;black3<=0;glyph4<=0;gx4<=0;gy4<=0;bounds4<=0;
   edge4<=0;on4<=0;black4<=0;ink5<=0;fg5<=0;bg5<=0;for(i=6;i<=8;i=i+1)colors[i]<=0;
  end else begin
   rx<=x-660;ry<=COMPACT ? ((y-14'd36)<<1):y-64;
   vp<={vp[6:0],layout!=0 && x>=660 && x<1220 && (COMPACT ? (y>=36 && y<176):(y>=64 && y<344))};
   col<=cn;row<=rn;
   lx<=rx-xb;ly<=ry-yb;
   note<=n;lx3<=lx;ly3<=ly;edge3<=lx<2 || ly<2;
   on3<=n<35 && keys[n];black3<=0;
   glyph4<=glyph;gx4<=gx;gy4<=gy;
   bounds4<=ly3>=18 && ly3<(COMPACT?38:28) && lx3>=10 && lx3<24;
   edge4<=edge3;on4<=on3;black4<=black3;
   ink5<=!edge4 && bounds4 && gx4<3 && glyph4[14-(({2'd0,gy4}<<1)+{2'd0,gy4}+{2'd0,gx4})];
   fg5<=black4?24'hc5dae8:24'h17252e;
   bg5<=edge4?24'h294456:on4?24'hffb74d:black4?24'h14212e:24'hb8d2de;
   colors[6]<=ink5?fg5:bg5;
   for(i=7;i<=8;i=i+1)colors[i]<=colors[i-1];
  end
 end
 assign color=colors[8];assign region=vp[7];
endmodule
