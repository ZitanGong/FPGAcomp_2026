// Eight pixel clocks, matching scope RGB and video sync. No framebuffer.
module touch_menu_hdmi(input clk,rst,input[13:0]x,y,input[1:0]page,
 input[2:0]category,item,input[5:0]note,input[15:0]value,
 input[9:0]cursor_x,cursor_y,input[15:0]a_n,d_n,s_lv,r_n,
 output[23:0]color,output region);
 reg[7:0]text_rom[0:4095] /* synthesis syn_romstyle="block_rom" */;
 reg[7:0]font_rom[0:1023] /* synthesis syn_romstyle="block_rom" */;
 initial begin $readmemh("rom/menu_text.hex",text_rom);$readmemh("rom/menu_font.hex",font_rom);end
 wire active=page!=0,graph=page==3 && category==1 && item==0;
 wire[13:0]rx=x-128,ry=y-64;
 wire panel=x>=128 && x<1152 && y>=64 && y<640;
 wire compact=x<640 && y<352;
 wire tile=page==1 || page==2;
 wire border=panel && y>=160 && ((rx[7:0]<2) || y==160 || y==384 || y==639);
 wire[3:0]screen=page==0?0:page==1?1:page==2?2+category:8+category;
 wire bar=page==3 && !graph && y>=350 && y<374 && x>=160 && x<1120;
 // Parameter geometry changes far more slowly than pixels. Compute bounds
 // separately so the pixel classifier only compares, without carry chains.
 reg[10:0]mark,ax,ax_end,dx,dx_end,re,re_end;
 reg[9:0]sy_start,sy_end;
 always @(posedge clk)begin
  mark<=11'd128+cursor_x;
  ax<=11'd128+a_n[15:8];ax_end<=11'd136+a_n[15:8];
  dx<=11'd384+d_n[15:8];dx_end<=11'd392+d_n[15:8];
  re<=11'd896+r_n[15:8];re_end<=11'd904+r_n[15:8];
  sy_start<=10'd556-s_lv[15:8];sy_end<=10'd568-s_lv[15:8];
 end
 wire graph_handle=graph && ((x>=ax && x<ax_end && y>=298 && y<310) ||
  (x>=dx && x<dx_end && y>=sy_start && y<sy_end) ||
  (x>=764 && x<776 && y>=sy_start && y<sy_end) ||
  (x>=re && x<re_end && y>=554 && y<566));
 wire graph_grid=graph && panel && y>=288 && y<576 && ((rx[7:0]<2) || y==560 || y==304);
 wire[9:0]graph_y;
 envelope_plot plot(.clk(clk),.rst(rst),.a(a_n),.d(d_n),.s(s_lv),.r(r_n),.column(rx[9:0]),.ordinate(graph_y));
 // Convert once per frame, outside the pixel-class path.
 reg[15:0]binary;reg[19:0]digits,bcd_work,bcd_adjust;reg[4:0]convert_step;reg negative;
 wire signed_value=category==2 && item!=0;
 wire[15:0]magnitude=signed_value && value[15]?(~value+1'b1):value;
 integer digit;
 always @*begin
  bcd_adjust=bcd_work;
  for(digit=0;digit<5;digit=digit+1)if(bcd_work[digit*4+:4]>=5)bcd_adjust[digit*4+:4]=bcd_work[digit*4+:4]+3;
 end
 always @(posedge clk)begin
  if(rst)begin convert_step<=0;binary<=0;bcd_work<=0;digits<=0;negative<=0;end
  else if(x==0 && y==0)begin binary<=magnitude;bcd_work<=0;convert_step<=16;negative<=signed_value && value[15];end
  else if(convert_step!=0)begin
   bcd_work<={bcd_adjust[18:0],binary[15]};binary<={binary[14:0],1'b0};convert_step<=convert_step-1'b1;
   if(convert_step==1)digits<={bcd_adjust[18:0],binary[15]};
  end
 end
 reg[3:0]screen1;reg[9:0]px1,py1;reg inside1,graph1;reg[13:0]absolute_y1;
 reg[1:0]page1;reg[2:0]category1,item1;
 reg[2:0]line;reg text_on;reg[11:0]text_address;
 wire[3:0]subscreen=category1+4'd2;
 reg[2:0]note_letter,note_octave;
 always @(posedge clk)begin note_letter<=note%7;note_octave<=note/7+2;end
 always @*begin
  line=0;text_on=0;
  if(page1==0)begin line=py1[8:6];text_on=py1<512 && !py1[5];end
  else if(py1<32)begin line=0;text_on=1;end
  else if(py1>=64 && py1<96)begin line=1;text_on=1;end
  else if(py1>=128 && py1<160)begin line=2;text_on=1;end
  else if(page1!=3 && py1>=352 && py1<384)begin line=4;text_on=1;end
  else if(page1==3 && py1>=192 && py1<224)begin line=6;text_on=1;end
  else if(page1==3 && category1==1 && item1==0 && py1>=512 && py1<544)begin line=5;text_on=1;end
  else if(page1==3 && py1>=544 && py1<576)begin line=7;text_on=1;end
  text_address={screen1,line,px1[9:5]};
  if(page1==3 && line==2)text_address={subscreen,(item1[2]?3'd4:3'd2),item1[1:0],px1[7:5]};
 end
 reg[7:0]character2,text2,glyph3;reg override2;reg[2:0]gx2,gx3,gy2;reg ink4;
 wire[7:0]font_character=override2?character2:text2;
 // Separate the synchronous ROM read from dynamic glyph substitution so the
 // vendor mapper can use one BSRAM port instead of a distributed LUT ROM.
 always @(posedge clk)text2<=text_rom[text_address];
 reg[23:0]bg1,bg2,bg3,bg4,colors[5:8];reg[7:0]regions;integer k;
 reg graph_lower2;reg[13:0]absolute_y2;reg[9:0]graph_upper2;
 always @(posedge clk)begin
  screen1<=screen;px1<=active?rx[9:0]:(x-32)<<1;py1<=active?ry[9:0]:(y-32)<<1;
  inside1<=active?panel:(x>=32 && x<608 && y>=32 && y<288);
  page1<=page;category1<=category;item1<=item;graph1<=graph && panel;absolute_y1<=y;
  bg1<=active?24'h171D4A:24'h202859;
  if(active && panel)bg1<=24'h242D61;
  if(tile && border)bg1<=24'h4B5795;
  if(bar)bg1<=x<mark?24'h55D7D0:24'h414D80;
  if(graph_grid)bg1<=24'h455380;
  if(graph_handle)bg1<=24'hA1F6EB;
  regions<={regions[6:0],active || compact};
  character2<=32;override2<=0;
  if(page1==3 && line==5 && category1==1 && item1==0)begin
   override2<=1;
   character2<=32;
   case(px1[9:5])0:character2<=65;8:character2<=68;16:character2<=83;24:character2<=82;endcase
  end
  if(page1==3 && line==2 && px1[9:5]>=8)begin character2<=32;override2<=1;end
  if(page1==3 && line==2 && category1==2)begin
   if(px1[9:5]==10)case(note_letter)
    0:character2<=67;1:character2<=68;2:character2<=69;3:character2<=70;
    4:character2<=71;5:character2<=65;6:character2<=66;
   endcase
   if(px1[9:5]==11)character2<=48+note_octave;
  end
  if(page1==3 && line==6 && px1[9:5]>=7 && px1[9:5]<13)begin
   override2<=1;
   case(px1[9:5])
    7:character2<=negative?45:32;
    8:character2<=digits[19:16]==0?32:48+digits[19:16];
    9:character2<=digits[19:12]==0?32:48+digits[15:12];
    10:character2<=digits[19:8]==0?32:48+digits[11:8];
    11:character2<=digits[19:4]==0?32:48+digits[7:4];
    12:character2<=48+digits[3:0];
   endcase
  end
  if(page1==3 && line==6 && px1[9:5]>=14 && px1[9:5]<19)begin
   override2<=1;
   character2<=32;
   if(category1==1 && item1!=3 && item1!=5 || category1==3 && item1==1)
    character2<=px1[9:5]==14?77:px1[9:5]==15?83:32;
   if(category1==1 && item1==3 || category1==3 && (item1==2 || item1==3 || item1==5))
    character2<=px1[9:5]==14?37:32;
   if(category1==2 && item1!=0)case(px1[9:5])
    14:character2<=67;15:character2<=69;16:character2<=78;17:character2<=84;18:character2<=83;
   endcase
  end
  if(!inside1 || !text_on)begin character2<=32;override2<=1;end
  gx2<=px1[4:2];gy2<=py1[4:2];bg2<=bg1;
  graph_lower2<=graph1 && absolute_y1>=graph_y;
  absolute_y2<=absolute_y1;graph_upper2<=graph_y+10'd3;
  glyph3<=font_rom[{font_character[6:0],gy2}];gx3<=gx2;bg3<=bg2;
  if(graph_lower2 && absolute_y2<graph_upper2)bg3<=24'h55D7D0;
  ink4<=glyph3[7-gx3];bg4<=bg3;
  colors[5]<=ink4?24'hEFF5FF:bg4;
  for(k=6;k<=8;k=k+1)colors[k]<=colors[k-1];
  if(rst)begin regions<=0;for(k=5;k<=8;k=k+1)colors[k]<=0;end
 end
 assign color=colors[8];assign region=regions[7];
endmodule
