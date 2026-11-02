// Local control plane. Coordinates: x=0..1023, raw y=0..575 (near to far).
// Every navigation requires a fresh single-finger contact. Exit quarantines
// the entire pad until all tracks are released, including additional fingers.
module touch_menu #(parameter CLK_HZ=52500000, parameter HOLD_MS=600)(
 input clk,rst,update,input[209:0]points,
 input cfg_ready,output reg cfg_valid,output reg[7:0]cfg_cmd,
 output reg[15:0]cfg_value,output[5:0]cfg_note,
 output reg[1:0]page,output reg[2:0]category,item,
 output reg[5:0]note,output blocked,
 input[15:0]a_n,d_n,s_lv,r_n,
 output reg[9:0]cursor_x,cursor_y,
 output reg[7:0]selected_cmd,
 output reg[15:0]edit_value
);
 `include "src/natural35/touch_menu_layout.vh"
 reg held,quarantine; reg[2:0]handle;
 reg[3:0]corners_raw,corners;
 reg[3:0]count_raw;reg[20:0]point_raw;integer i;
 always @* begin
  count_raw=0;point_raw=0;corners_raw=0;
  for(i=0;i<10;i=i+1)if(points[i*21+20])begin count_raw=count_raw+1'b1;point_raw=points[i*21+:21];
   if(points[i*21+10+:10]<96)begin
    if(points[i*21+:10]<64)corners_raw[0]=1;
    if(points[i*21+:10]>=512)corners_raw[1]=1;
   end
   if(points[i*21+10+:10]>=928)begin
    if(points[i*21+:10]<64)corners_raw[2]=1;
    if(points[i*21+:10]>=512)corners_raw[3]=1;
   end
  end
 end
 reg[3:0]count;reg[20:0]point;reg update_q;
 always @(posedge clk)begin
  if(rst)begin count<=0;point<=0;corners<=0;update_q<=0;end
  else begin update_q<=update;if(update)begin count<=count_raw;point<=point_raw;corners<=corners_raw;end end
 end
 wire[9:0]x=point[19:10],y=point[9:0];
 wire[9:0]view_y=10'd575-y;
 wire[2:0]tile=menu_tile(x,view_y);
 wire valid_tile=menu_card(x,view_y) && tile<menu_count(page,category);
 localparam MS_DIV=CLK_HZ/1000;
 reg[$clog2(MS_DIV+1)-1:0]ms_div;
 reg[9:0]corner_ms;reg[6:0]stale_ms;
 wire four_corners=count==4 && corners==15 && stale_ms<100;
 wire enter_menu=page==0 && !quarantine && four_corners && corner_ms>=HOLD_MS;
 always @(posedge clk)begin
  if(rst)begin ms_div<=0;corner_ms<=0;stale_ms<=100;end
  else begin
   if(update_q)stale_ms<=0;
   if(ms_div==MS_DIV-1)begin
    ms_div<=0;if(!update_q && stale_ms<100)stale_ms<=stale_ms+1'b1;
    if(page==0 && !quarantine && four_corners)begin if(corner_ms<HOLD_MS)corner_ms<=corner_ms+1'b1;end
    else corner_ms<=0;
   end else ms_div<=ms_div+1'b1;
   if(!four_corners || page!=0)corner_ms<=0;
  end
 end
 wire choice=menu_choice(category,item);
 wire fresh=!held && count==1;
 wire[9:0]sx=x<64?0:x>959?895:x-64;
 // 10-bit x maps exactly to full 16-bit endpoint, no general divider.
 wire[15:0]linear={x,x[9:4]};
 wire[18:0]cents_scaled=x*9'd400;
 wire signed[15:0]cents=$signed({1'b0,cents_scaled[18:10]})-16'sd200;
 wire[23:0]delay_scaled=x*14'd12816;
 wire[24:0]feedback_scaled=x*15'd24576;
 wire[17:0]tempo_scaled=x*8'd210;
 wire[9:0]sustain_position=y-10'd79;
 wire[21:0]bend_down=(10'd512-x)*12'd3575;
 wire[21:0]bend_up=(x-10'd512)*12'd4013;
 assign blocked=page!=0 || quarantine || four_corners;
 assign cfg_note=note;
 reg[7:0]command; reg[15:0]value;reg[2:0]pick;
 always @* begin
  command=0;value=0;pick=handle;
  case(category)
   0:case(item)
    0:begin command=8'h01;value={14'd0,x[9:8]};end
    1:begin command=8'h02;value={13'd0,x[9:7]};end
    default:begin command=8'h0f;value={15'd0,x[9]};end
   endcase
   1:begin
    if(item==0)begin
     // Four independent horizontal bands; D and S share the D/S handle.
     if(fresh)pick=x<256?0:x<512?1:x<768?2:3;
     case(pick)
      0:begin command=8'h24;value=x>=255?16'hffff:{x[7:0],x[7:0]};end
      1:begin command=8'h25;value=x<=256?0:x>=511?16'hffff:{x[7:0],x[7:0]};end
      2:begin command=8'h26;value=y<=79?0:y>=334?16'hffff:{sustain_position[7:0],sustain_position[7:0]};end
      default:begin command=8'h27;value=x<=768?0:{x[7:0],x[7:0]};end
     endcase
    end else if(item<5)begin command=8'h23+item;value=linear;end
    else begin command=8'h22;value={15'd0,x[9]};end
   end
   2:begin
    if(item==1)begin command=8'h30;value=x==1023?16'd200:cents;end
    else if(item==2)begin command=8'h23;value=x<512?-$signed({1'b0,bend_down[21:9]}):x==1023?16'd4013:{3'd0,bend_up[21:9]};end
   end
   3:case(item)
    0:begin command=8'h28;value={15'd0,x[9]};end
    1:begin command=8'h29;value=x==1023?16'd12817:1+delay_scaled[23:10];end
    2:begin command=8'h2a;value=x==1023?16'd24576:feedback_scaled[24:10];end
    3:begin command=8'h2b;value=x==1023?16'd32768:{1'b0,x,5'd0};end
    4:begin command=8'h2c;value={15'd0,x[9]};end
    5:begin command=8'h2d;value=x==1023?16'd32768:{1'b0,x,5'd0};end
    6:begin command=8'h2e;value={14'd0,x[9:8]};end
    7:begin command=8'h2f;value=x<341?0:x<682?1:2;end
   endcase
   4:begin
    if(item==0)begin command=8'h20;value=x<341?1:x<682?2:3;end
    else if(item==2)begin command=8'h57;value=0;end
    else begin command=8'h0f;value={15'd0,x[9]};end
   end
   5:begin command=8'h31;value={13'd0,item};end
   6:if(item==1)begin command=8'h52;value=x==1023?240:30+tempo_scaled[17:10];end
  endcase
 end
 always @(posedge clk)begin
  if(rst)begin
   page<=0;category<=0;item<=0;note<=14;held<=0;quarantine<=0;handle<=0;
   cfg_valid<=0;cfg_cmd<=0;cfg_value<=0;cursor_x<=0;cursor_y<=0;selected_cmd<=0;edit_value<=0;
  end else begin
   if(cfg_valid && cfg_ready)cfg_valid<=0;
   if(update_q)begin
    held<=count!=0;
    if(count==0)quarantine<=0;
    else if(count>1 && page!=0)quarantine<=1;
    if(enter_menu && (!cfg_valid || cfg_ready))begin
     page<=1;quarantine<=1;cfg_valid<=1;cfg_cmd<=8'h05;cfg_value<=0;
    end
    if(count==1)begin
     cursor_x<=x;cursor_y<=y;
     if(page!=0 && fresh && y>=512)begin
      if(page==3 && category==4 && item==2 && (!cfg_valid || cfg_ready))begin cfg_valid<=1;cfg_cmd<=8'h57;cfg_value<=0;end
      if(x>=896)begin page<=0;quarantine<=1;end
      else if(x<128)begin page<=page-1'b1;quarantine<=1;end
     end else if(page!=0 && !quarantine && y<480)begin
      if(page==1 && fresh && valid_tile)begin category<=tile;page<=2;quarantine<=1;end
      else if(page==2 && fresh && valid_tile)begin
       item<=tile;page<=3;quarantine<=1;
       if(category==5 && (!cfg_valid || cfg_ready))begin cfg_valid<=1;cfg_cmd<=8'h31;cfg_value<=tile;end
       if(category==6 && tile>=2 && (!cfg_valid || cfg_ready))begin
        cfg_valid<=1;cfg_cmd<=8'h50;cfg_value<=tile==2?1:tile==3?2:0;
        page<=tile==2?0:2;
       end
      end
      else if(page==3 && view_y>=(choice || (category==6 && item==0)?144:160) && view_y<528)begin
       if(category==6 && item==0)begin
        if(fresh && menu_card(x,view_y) && !tile[2] && (!cfg_valid || cfg_ready))begin
         cfg_valid<=1;cfg_cmd<=8'h51;cfg_value<=tile;quarantine<=1;
        end
       end else if(choice)begin
        if(fresh && menu_card(x,view_y) && tile<menu_choices(category,item) && (!cfg_valid || cfg_ready))begin
         cfg_valid<=1;cfg_cmd<=command;cfg_value<=category==4 && item==0?tile+1'b1:category==4 && item==2?3-tile:tile;
         selected_cmd<=command;quarantine<=1;
        end
       end else if(category==2 && item==0)begin
        // 7 columns x 5 rows, C2 at the near left corner.
        if(menu_note_hit(x,view_y))note<=menu_note_row(view_y)*6'd7+menu_note_col(x);
       end else if((!cfg_valid || cfg_ready) && command!=0)begin
        cfg_valid<=1;cfg_cmd<=command;cfg_value<=value;
        selected_cmd<=command;edit_value<=value;handle<=pick;
       end
      end
     end
    end
   end
  end
 end
endmodule
