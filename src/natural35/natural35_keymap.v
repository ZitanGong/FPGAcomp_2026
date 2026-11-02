// Software-defined keys over existing ten stable touch IDs. No detector or
// electrode geometry changes. Layout 1: five rows/seven columns, 2: four/eight.
module natural35_keymap(input clk,rst,input[1:0]layout,input update,
 input[209:0]points,input[79:0]velocity,
 output reg[34:0]keys,output reg[279:0]gains,output reg done);
 reg[1:0]last_layout;reg busy;reg[3:0]idx;
 reg[209:0]snapshot;reg[79:0]vel_snapshot;
 reg[34:0]next_keys;reg[279:0]next_gains;
 reg[9:0]was_valid;reg[2:0]last_col[0:9],last_row[0:9];
 reg[2:0]stage;
 reg[20:0]p;reg[7:0]v;reg[2:0]old_col,old_row;reg old_valid;
 reg[10:0]left_q,right_q,top_q,bottom_q;
 reg[2:0]c_q,r_q;reg[5:0]note_q;reg[7:0]previous_gain;
 wire[9:0]px=p[19:10],py=p[9:0];
 wire[12:0]x7=({3'd0,px}<<3)-{3'd0,px};
 wire[2:0]col=layout==2 ? {1'b0,px[9:7]} : x7[12:10];
 wire[2:0]row=layout==2 ? (py<144?0:py<288?1:py<432?2:3) :
   (py<116?0:py<231?1:py<346?2:py<461?3:4);
 // A four-pixel boundary guard prevents stationary contact-centroid noise
 // from repeatedly retriggering adjacent keys. Only stabilises transitions.
 function[12:0]edge7;input[3:0]v;begin case(v)
  0:edge7=0;1:edge7=146;2:edge7=292;3:edge7=438;4:edge7=585;5:edge7=731;6:edge7=877;default:edge7=1024;endcase end endfunction
 function[12:0]edge5;input[3:0]v;begin case(v)
  0:edge5=0;1:edge5=115;2:edge5=230;3:edge5=345;4:edge5=460;default:edge5=576;endcase end endfunction
 wire[12:0]rr={10'd0,old_row},rn=rr+13'd1;
 wire[12:0]left_x=layout==2 ? {old_col,7'd0} : edge7({1'b0,old_col});
 wire[12:0]right_x=layout==2 ? ({1'b0,old_col}+13'd1)<<7 : edge7({1'b0,old_col}+4'd1);
 wire[12:0]top_y=layout==2 ? (rr<<7)+(rr<<4) : edge5({1'b0,old_row});
 wire[12:0]bottom_y=layout==2 ? (rn<<7)+(rn<<4) : edge5({1'b0,old_row}+4'd1);
 // Expand the upper bounds in the preceding stage. All guard coordinates
 // fit in 11 bits (maximum 1028); avoid a 32-bit unsized add before compare.
 wire[10:0]guard_x={1'b0,px}+11'd4,guard_y={1'b0,py}+11'd4;
 wire keep_col=old_valid && guard_x>=left_q && {1'b0,px}<right_q;
 wire keep_row=old_valid && guard_y>=top_q && {1'b0,py}<bottom_q;
 wire[2:0]c=keep_col?old_col:col,r=keep_row?old_row:row;
 integer i;
 always @(posedge clk)begin
  if(rst || layout!=last_layout || layout==0)begin
   last_layout<=rst?0:layout;busy<=0;idx<=0;keys<=0;gains<={35{8'd128}};
   done<=0;next_keys<=0;next_gains<=0;was_valid<=0;snapshot<=0;vel_snapshot<=0;
   stage<=0;p<=0;v<=0;old_col<=0;old_row<=0;old_valid<=0;
   left_q<=0;right_q<=0;top_q<=0;bottom_q<=0;c_q<=0;r_q<=0;note_q<=0;previous_gain<=0;
   for(i=0;i<10;i=i+1)begin last_col[i]<=0;last_row[i]<=0;end
  end else begin
   done<=0;
   if(!busy)begin
    if(update)begin snapshot<=points;vel_snapshot<=velocity;next_keys<=0;next_gains<=0;idx<=0;busy<=1;stage<=0;end
   end else if(idx<10)begin
    // Seven short stages replace idx -> history mux -> boundary arithmetic ->
    // note -> 35:1 gain mux -> comparison -> 280-bit write-enable in one clock.
    // Snapshot and atomic publication semantics are unchanged.
    case(stage)
     0:begin p<=snapshot[idx*21+:21];v<=vel_snapshot[idx*8+:8];
       old_col<=last_col[idx];old_row<=last_row[idx];old_valid<=was_valid[idx];stage<=1;end
     1:begin left_q<=left_x;right_q<=right_x+13'd4;top_q<=top_y;bottom_q<=bottom_y+13'd4;stage<=2;end
     2:begin c_q<=c;r_q<=r;stage<=3;end
     3:begin note_q<=layout==2?{r_q,c_q}:6'd28-({r_q,3'd0}-{3'd0,r_q})+c_q;
       was_valid[idx]<=p[20];if(p[20])begin last_col[idx]<=c_q;last_row[idx]<=r_q;end stage<=4;end
     4:begin previous_gain<=next_gains[note_q*8+:8];stage<=5;end
     5:begin if(p[20])begin next_keys[note_q]<=1;
       if(v>previous_gain)next_gains[note_q*8+:8]<=v;end stage<=6;end
     6:begin idx<=idx+1'b1;stage<=0;end
    endcase
   end else begin keys<=next_keys;gains<=next_gains;busy<=0;done<=1;end
  end
 end
endmodule
