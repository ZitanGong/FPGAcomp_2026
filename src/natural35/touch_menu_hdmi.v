// Eight pixel clocks, matching scope RGB and sync. Text uses small ROMs only.
module touch_menu_hdmi(input clk,rst,input[13:0]x,y,input[1:0]page,
 input[2:0]category,item,input[5:0]note,input[15:0]value,
 input[9:0]cursor_x,cursor_y,input[15:0]a_n,d_n,s_lv,r_n,
 output[23:0]color,output region);
 `include "src/natural35/touch_menu_layout.vh"
 reg[7:0]text_rom[0:4095] /* synthesis syn_romstyle="block_rom" */;
 reg[15:0]font_rom[0:4095] /* synthesis syn_romstyle="block_rom" */;
 initial begin $readmemh("rom/menu_text.hex",text_rom);$readmemh("rom/menu_font.hex",font_rom);end
 localparam BG=24'hEFF3FA,INK=24'h283858,MUTED=24'h536580,BLUE=24'h4666EB,
  EDGE=24'hDCE3EF,NAVY=24'h242E65,CYAN=24'h80E4DB,WHITE=24'hFFFFFF;
 wire active=page!=0,graph=page==3 && category==1 && item==0;
 wire note_grid=page==3 && category==2 && item==0;
 // Split geometry from text selection. This uses one of the former RGB
 // padding stages, so the external latency remains eight pixel clocks.
 wire raw_panel=x>=128 && x<1152 && y>=64 && y<640;
 wire[9:0]raw_u=x-128,raw_v=y-64;
 wire[2:0]raw_tile=menu_tile(raw_u,raw_v);
 wire[2:0]raw_nc=menu_note_col(raw_u),raw_nr=menu_note_row(raw_v);
 reg[13:0]xq,yq;
 reg panel,card;
 reg[9:0]u,v,card_y,nx,ny;
 reg[7:0]card_x;
 reg[2:0]tile,nc,nr;
 always @(posedge clk)begin
  xq<=x;yq<=y;u<=raw_u;v<=raw_v;panel<=raw_panel;
  tile<=raw_tile;card<=raw_panel && menu_card(raw_u,raw_v) && raw_tile<menu_count(page,category);
  card_x<=raw_u[7:0];card_y<=raw_v-(raw_tile[2]?10'd352:10'd144);
  nc<=raw_nc;nr<=raw_nr;
  nx<=raw_u-menu_note_left(raw_nc);ny<=raw_v-menu_note_top(raw_nr);
 end
 wire[5:0]note_id=nr*6'd7+nc;
 wire note_card=panel && u>=8 && u<1016 && v>=160 && v<520 && nx>=4 && nx<140 && ny>=4 && ny<68;
 wire[3:0]screen=page==0?0:page==1?1:page==2?2+category:8+category;
 wire[9:0]graph_y;
 envelope_plot plot(.clk(clk),.rst(rst),.a(a_n),.d(d_n),.s(s_lv),.r(r_n),.column(u),.ordinate(graph_y));
 reg[10:0]ax,dx,re,mark;reg[9:0]sy;
 reg[15:0]slider_factor;reg[31:0]slider_product;reg[9:0]slider_position;
 wire[15:0]slider_input=category==2?value+16'd200:value;
 always @*begin
  slider_factor=category==2?16'd2619:category==3 && item==1?16'd4190:
    category==3 && item==2?16'd13967:16'd10476;
  slider_position=slider_product[19:10];
  case(category)
   0:slider_position=item==0?{value[1:0],8'd128}:item==1?{value[2:0],7'd64}:{value[0],9'd256};
   1:case(item)1:slider_position=a_n[15:6];2:slider_position=d_n[15:6];
    3:slider_position=s_lv[15:6];4:slider_position=r_n[15:6];5:slider_position={value[0],9'd256};endcase
   3:case(item)0,4:slider_position={value[0],9'd256};6:slider_position={value[1:0],8'd128};
    7:slider_position=value==0?170:value==1?512:853;endcase
   4:slider_position=item==0?(value==1?170:value==2?512:853):{value[0],9'd256};
  endcase
 end
 always @(posedge clk)begin
  ax<=128+a_n[15:8];dx<=384+d_n[15:8];re<=896+r_n[15:8];
  sy<=560-s_lv[15:8];slider_product<=slider_input*slider_factor;mark<=128+slider_position;
 end
 // BCD conversion outside the pixel classifier.
 reg[15:0]binary;reg[19:0]digits,bcd_work,bcd_adjust;reg[4:0]steps;reg negative;
 wire signed_value=category==2 && item!=0;
 wire[15:0]magnitude=signed_value && value[15]?(~value+1'b1):value;
 integer digit;
 always @*begin
  bcd_adjust=bcd_work;
  for(digit=0;digit<5;digit=digit+1)if(bcd_work[digit*4+:4]>=5)bcd_adjust[digit*4+:4]=bcd_work[digit*4+:4]+3;
 end
 always @(posedge clk)begin
  if(rst)begin steps<=0;binary<=0;bcd_work<=0;digits<=0;negative<=0;end
  else if(xq==0 && yq==0)begin binary<=magnitude;bcd_work<=0;steps<=16;negative<=signed_value && value[15];end
  else if(steps!=0)begin bcd_work<={bcd_adjust[18:0],binary[15]};binary<={binary[14:0],1'b0};steps<=steps-1'b1;
   if(steps==1)digits<={bcd_adjust[18:0],binary[15]};end
 end
 function[7:0]letter;input[2:0]n;begin case(n)0:letter=67;1:letter=68;2:letter=69;3:letter=70;4:letter=71;5:letter=65;default:letter=66;endcase end endfunction
 reg[2:0]note_letter,note_octave;
 always @(posedge clk)begin note_letter<=note%7;note_octave<=note/7+2;end
 // Text origins are local to their own card, never the global pixel grid.
 reg[3:0]text_screen;reg[2:0]line;reg[4:0]index;
 reg[9:0]tx,ty;reg text_on,font_large,dynamic;reg[7:0]ch;
 reg[23:0]bg,fg;reg[9:0]local_x,local_y;
 always @*begin
  bg=active?BG:NAVY;fg=INK;text_screen=screen;line=0;index=0;
  tx=0;ty=0;text_on=0;font_large=1;dynamic=0;ch=32;local_x=0;local_y=0;
  if(active && panel)begin
   // Header buttons occupy exactly the touch corner regions.
   if(v<64 && (u<128 || u>=896))bg=u<128?WHITE:BLUE;
   if(v>=16 && v<48 && ((u>=32 && u<96)||(u>=928 && u<992)))begin
    tx=u-(u>=896?928:32);ty=v-16;index=(u>=896?28:0)+(tx>>5);text_on=1;fg=u>=896?WHITE:INK;
   end
   if(v>=88 && v<120 && u>=32 && u<800)begin tx=u-32;ty=v-88;line=1;index=tx>>5;text_on=1;end
   if(v>=552 && v<568 && u>=32 && u<544)begin tx=u-32;ty=v-552;line=7;index=tx>>4;font_large=0;text_on=1;fg=MUTED;end
   if((page==1 || page==2) && card)begin
    bg=WHITE;
    if(card_x==16 || card_x==239 || card_y==0 || card_y==175)bg=EDGE;
    if(card_x>=16 && card_x<20 && card_y>=24 && card_y<152)bg=BLUE;
    if(card_x>=40 && card_x<72 && card_y>=24 && card_y<40)begin
     tx=card_x-40;ty=card_y-24;font_large=0;text_on=1;dynamic=1;ch=tx<16?48:49+tile;fg=BLUE;
    end
    if(card_x>=40 && card_x<232 && card_y>=64 && card_y<96)begin
     tx=card_x-40;ty=card_y-64;text_on=1;line=tile[2]?4:2;index={tile[1:0],3'd0}+(tx>>5);
    end
    if(card_x>=40 && card_x<168 && card_y>=112 && card_y<128)begin
     tx=card_x-40;ty=card_y-112;font_large=0;text_on=1;line=tile[2]?5:3;index={tile[1:0],3'd0}+(tx>>4);fg=MUTED;
    end
   end
   if(page==3)begin
    if(v>=128 && v<144 && u>=32 && u<160)begin
     tx=u-32;ty=v-128;font_large=0;text_on=1;text_screen=2+category;line=item[2]?4:2;index={item[1:0],3'd0}+(tx>>4);fg=MUTED;
    end
    if(v>=160 && v<528)bg=graph?NAVY:WHITE;
    if(graph)begin
     if(v>=224 && v<=496 && (u[7:0]==0 || v==240 || v==496))bg=24'h3A477C;
     if(v>=176 && v<192)begin tx={2'd0,u[7:0]}-32;ty=v-176;font_large=0;text_on=u[7:0]>=32 && u[7:0]<96;line=4;index={u[9:8],3'd0}+(tx>>4);fg=24'hD8E4FF;end
     if((xq>=ax && xq<ax+8 && yq>=298 && yq<310) ||
       (xq>=dx && xq<dx+8 && yq>=sy-6 && yq<sy+6) ||
       (u>=636 && u<648 && yq>=sy-6 && yq<sy+6) ||
       (xq>=re && xq<re+8 && yq>=554 && yq<566))bg=CYAN;
    end else if(note_grid)begin
     if(note_card)begin
      bg=note_id==note?BLUE:24'hF1F4FA;
      if(nx==4 || nx==139 || ny==4 || ny==67)bg=note_id==note?BLUE:EDGE;
      if(nx>=40 && nx<104 && ny>=20 && ny<52)begin
       tx=nx-40;ty=ny-20;text_on=1;dynamic=1;ch=tx<32?letter(nc):50+nr;fg=note_id==note?WHITE:INK;
      end
     end
    end else begin
     if(v>=200 && v<232 && u>=32 && u<128)begin tx=u-32;ty=v-200;line=6;index=tx>>5;text_on=1;fg=MUTED;end
     if(v>=200 && v<232 && u>=160 && u<352)begin
      tx=u-160;ty=v-200;text_on=1;dynamic=1;fg=BLUE;
      case(tx[7:5])0:ch=negative?45:32;1:ch=digits[19:16]==0?32:48+digits[19:16];
       2:ch=digits[19:12]==0?32:48+digits[15:12];3:ch=digits[19:8]==0?32:48+digits[11:8];
       4:ch=digits[19:4]==0?32:48+digits[7:4];default:ch=48+digits[3:0];endcase
     end
     if(v>=208 && v<224 && u>=384 && u<464)begin
      tx=u-384;ty=v-208;font_large=0;text_on=1;dynamic=1;fg=MUTED;
      if(category==2)case(tx[6:4])0:ch=67;1:ch=69;2:ch=78;3:ch=84;4:ch=83;endcase
      else if(category==1 && item!=3 && item!=5 || category==3 && item==1)ch=tx<16?77:tx<32?83:32;
      else if(category==1 && item==3 || category==3 && (item==2 || item==3 || item==5))ch=tx<16?37:32;
     end
     if(category==2 && v>=272 && v<304 && u>=48 && u<112)begin tx=u-48;ty=v-272;text_on=1;dynamic=1;ch=tx<32?letter(note_letter):48+note_octave;end
     if(v>=336 && v<352)bg=xq<mark?BLUE:EDGE;
     if(v>=328 && v<360 && xq>=mark && xq<mark+6)bg=BLUE;
     if(v>=416 && v<432 && u>=48 && u<304)begin tx=u-48;ty=v-416;font_large=0;text_on=1;line=3;index=tx>>4;fg=MUTED;end
    end
   end
  end
  if(!active)begin
   fg=WHITE;text_screen=0;font_large=0;
   if(xq>=48 && xq<592 && yq>=64 && yq<96)begin tx=xq-48;ty=yq-64;line=0;index=tx>>5;text_on=1;font_large=1;end
   if(xq>=48 && xq<560 && yq>=120 && yq<136)begin tx=xq-48;ty=yq-120;line=1;index=tx>>4;text_on=1;fg=CYAN;end
   if(xq>=48 && xq<560 && yq>=176 && yq<192)begin tx=xq-48;ty=yq-176;line=2;index=tx>>4;text_on=1;end
   if(xq>=48 && xq<560 && yq>=224 && yq<240)begin tx=xq-48;ty=yq-224;line=3;index=tx>>4;text_on=1;fg=24'hBBC9EC;end
   if(panel && v<64 && u>=896)begin
    bg=BLUE;fg=WHITE;
    if(v>=16 && v<48 && u>=928 && u<992)begin tx=u-928;ty=v-16;font_large=1;text_on=1;text_screen=1;line=1;index=tx>>5;end
   end
  end
 end
 reg[11:0]address1;reg[3:0]gx1,gy1,gx2,gy2,gx3;reg[7:0]ch1,ch2,text2;
 reg dynamic1,dynamic2,on1,on2,on3;reg[15:0]glyph3;reg ink4;
 reg[23:0]bg1,bg2,bg3,bg4,fg1,fg2,fg3,fg4,colors[5:7];
 reg[6:0]regions;reg graph1,graph_lower2;reg[13:0]y1,y2;reg[9:0]upper2,previous_y;integer k;
 always @(posedge clk)begin
  address1<={text_screen,line,index};gx1<=font_large?tx[4:1]:tx[3:0];gy1<=font_large?ty[4:1]:ty[3:0];
  ch1<=ch;dynamic1<=dynamic;on1<=text_on;bg1<=bg;fg1<=fg;
  graph1<=graph && panel && v>=224 && v<512;y1<=yq;
  regions<={regions[5:0],active || (xq<640 && yq<352) || (panel && v<64 && u>=896)};
  text2<=text_rom[address1];ch2<=ch1;dynamic2<=dynamic1;gx2<=gx1;gy2<=gy1;on2<=on1;bg2<=bg1;fg2<=fg1;
  previous_y<=graph_y;
  graph_lower2<=graph1 && y1>=(graph_y<previous_y?graph_y:previous_y);
  y2<=y1;upper2<=(graph_y>previous_y?graph_y:previous_y)+3;
  glyph3<=font_rom[{(dynamic2?ch2:text2),gy2}];gx3<=gx2;on3<=on2;bg3<=bg2;fg3<=fg2;
  if(graph_lower2 && y2<upper2)bg3<=CYAN;
  ink4<=on3 && glyph3[15-gx3];bg4<=bg3;fg4<=fg3;
  colors[5]<=ink4?fg4:bg4;
  for(k=6;k<=7;k=k+1)colors[k]<=colors[k-1];
  if(rst)begin regions<=0;for(k=5;k<=7;k=k+1)colors[k]<=0;end
 end
 assign color=colors[7];assign region=regions[6];
endmodule
