// Eight-clock pixel path. A true TOTAL output peak meter, not an FFT.
// The separate 35 indicators below it show held keys, not per-note energy.
module natural35_meter_hdmi(input clk,rst,input[13:0]x,y,input[5:0]level,
 input[34:0]keys,output[23:0]color,output region,input[34:0]active);
reg[13:0]draw_x,draw_y;
always @(posedge clk)begin draw_x<=x;draw_y<=y;end
function[34:0]font;
 input[7:0]ch;
 begin case(ch)
 "0":font=35'b01110_10001_10011_10101_11001_10001_01110;
 "1":font=35'b00100_01100_00100_00100_00100_00100_01110;
 "2":font=35'b01110_10001_00001_00010_00100_01000_11111;
 "3":font=35'b11110_00001_00001_01110_00001_00001_11110;
 "4":font=35'b00010_00110_01010_10010_11111_00010_00010;
 "5":font=35'b11111_10000_10000_11110_00001_00001_11110;
 "6":font=35'b01110_10000_10000_11110_10001_10001_01110;
 "A":font=35'b01110_10001_10001_11111_10001_10001_10001;
 "B":font=35'b11110_10001_10001_11110_10001_10001_11110;
 "C":font=35'b01110_10001_10000_10000_10000_10001_01110;
 "D":font=35'b11110_10001_10001_10001_10001_10001_11110;
 "E":font=35'b11111_10000_10000_11110_10000_10000_11111;
 "F":font=35'b11111_10000_10000_11110_10000_10000_10000;
 "G":font=35'b01110_10001_10000_10111_10001_10001_01110;
 "K":font=35'b10001_10010_10100_11000_10100_10010_10001;
 "L":font=35'b10000_10000_10000_10000_10000_10000_11111;
 "O":font=35'b01110_10001_10001_10001_10001_10001_01110;
 "P":font=35'b11110_10001_10001_11110_10000_10000_10000;
 "S":font=35'b01111_10000_10000_01110_00001_00001_11110;
 "T":font=35'b11111_00100_00100_00100_00100_00100_00100;
 "U":font=35'b10001_10001_10001_10001_10001_10001_01110;
 "Y":font=35'b10001_10001_01010_00100_00100_00100_00100;
 "-":font=35'b00000_00000_00000_11111_00000_00000_00000;
 default:font=0;
 endcase end
endfunction
function glyph;
 input[7:0]ch;input integer bx,by;reg[34:0]bits;
 begin bits=font(ch);glyph=0;
 if(x>=bx && x<bx+10 && y>=by && y<by+14)
 glyph=bits[34-((y-by)>>1)*5-((x-bx)>>1)];end
endfunction
localparam[87:0]TITLE="OUTPUT PEAK";
localparam[71:0]SUBTITLE="KEY GATES";
localparam[31:0]UNIT="DBFS";
// One character lookup per pixel, instead of one copy of the font for every
// label. The font and glyph selection have separate registered stages.
function[7:0]screen_char;
 input[9:0]cx,cy;integer j;
 begin
 screen_char=" ";
 if(cy==25 && cx>=3 && cx<14)screen_char=TITLE[(13-cx)*8+:8];
 if(cy==25 && cx>=74 && cx<78)screen_char=UNIT[(77-cx)*8+:8];
 if(cy==34 && cx>=3 && cx<12)screen_char=SUBTITLE[(11-cx)*8+:8];
 if(cy==31)begin
  for(j=0;j<6;j=j+1)begin
   if(cx==(44+j*200)/16)screen_char="-";
   if(cx==(44+j*200)/16+1)screen_char="6"-j;
   if(cx==(44+j*200)/16+2)screen_char="0";
  end
  if(cx==77)screen_char="0";
 end
 if(cy==42)for(j=0;j<5;j=j+1)begin
  if(cx==5+j*14)screen_char="C";
  if(cx==6+j*14)screen_char="2"+j;
 end
 end
endfunction
integer i;reg[23:0]rgb;
reg track_on,green_on,yellow_on,red_on,key_on,tail_on;
reg[23:0]pipe[0:7];reg[7:0]area;
reg[7:0]char1;reg[34:0]bits2;
reg[2:0]row1,col1,row2,col2;reg glyph3;
always @*begin
 track_on=0;green_on=0;yellow_on=0;red_on=0;key_on=0;tail_on=0;
 for(i=0;i<60;i=i+1)begin
  if(draw_x>=44+i*20 && draw_x<61+i*20 && draw_y>=436 && draw_y<484)begin
   track_on=1;
   green_on=green_on|(level>i && i<48);
   yellow_on=yellow_on|(level>i && i>=48 && i<57);
   red_on=red_on|(level>i && i>=57);
  end
 end
 for(i=0;i<35;i=i+1)begin
  if(draw_x>=80+i*32 && draw_x<108+i*32 && draw_y>=582 && draw_y<656)begin
   track_on=1;key_on=key_on|keys[i];tail_on=tail_on|active[i];
  end
 end
 rgb=red_on?24'hff5050:key_on || green_on?24'h00d8ff:
     yellow_on || tail_on?24'hffbf40:track_on?24'h1c3040:24'h0f1822;
end
integer p;
always @(posedge clk)begin
 if(rst)begin area<=0;char1<=0;bits2<=0;row1<=0;col1<=0;row2<=0;col2<=0;glyph3<=0;for(p=0;p<8;p=p+1)pipe[p]<=0;end
 else begin
  area<={area[6:0],x>=20 && x<1260 && y>=380 && y<710};pipe[0]<=rgb;
  char1<=screen_char(draw_x[13:4],draw_y[13:4]);row1<=draw_y[3:1];col1<=draw_x[3:1];
  bits2<=font(char1);row2<=row1;col2<=col1;
  glyph3<=row2<7 && col2<5 && bits2[34-row2*5-col2];
  pipe[1]<=pipe[0];pipe[2]<=pipe[1];pipe[3]<=glyph3?24'hc8d8e8:pipe[2];
  for(p=4;p<8;p=p+1)pipe[p]<=pipe[p-1];
 end
end
assign color=pipe[6];assign region=area[7];
endmodule
