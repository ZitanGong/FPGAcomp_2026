// Serial coordinate normalization: 10 contacts / 32 clocks. No audio arithmetic.
// Raw y=0 is the user's near edge; screen and canonical engine y point down.
module natural35_layout_adapter(input clk,rst,input[1:0]layout,input update,
 input[209:0]points,input[79:0]velocity,
 output reg[209:0]mapped,screen,output reg[79:0]gains,output reg done);
 reg[9:0]ymap[0:4095] /* synthesis syn_romstyle="block_rom" */;
 initial $readmemh("rom/natural35_layout_y.hex",ymap);
 reg[1:0]previous_layout,view,state;
 reg[3:0]idx;
 reg[209:0]snapshot,next_mapped,next_screen;
 reg[79:0]vel;
 reg[20:0]p;
 reg[9:0]yq;
 wire[9:0]safe_y=p[9:0]>575?10'd575:p[9:0];
 always @(posedge clk)yq<=ymap[{view,p[9:0]}];
 always @(posedge clk)begin
  if(rst)begin
   previous_layout<=0;view<=0;state<=0;idx<=0;snapshot<=0;
   next_mapped<=0;next_screen<=0;vel<=0;p<=0;mapped<=0;screen<=0;gains<=0;done<=0;
  end else begin
   done<=0;
   if(layout!=previous_layout)begin
    previous_layout<=layout;view<=layout;snapshot<=points;vel<=velocity;
    idx<=0;state<=1;next_mapped<=0;next_screen<=0;mapped<=0;
   end else case(state)
    0:if(update)begin snapshot<=points;vel<=velocity;view<=layout;idx<=0;state<=1;end
    1:begin p<=snapshot[idx*21+:21];state<=2;end
    2:state<=3;
    3:begin
     next_mapped[idx*21+:21]<={p[20],p[19:10],yq};
     next_screen[idx*21+:21]<={p[20],p[19:10],10'd575-safe_y};
     if(idx==9)begin state<=0;mapped<={p[20],p[19:10],yq,next_mapped[188:0]};
      screen<={p[20],p[19:10],10'd575-safe_y,next_screen[188:0]};gains<=vel;done<=1;
     end else begin idx<=idx+1'b1;state<=1;end
    end
   endcase
  end
 end
endmodule
