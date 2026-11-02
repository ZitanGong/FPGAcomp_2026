`timescale 1ns/1ps
module tb_touch_menu;
reg clk=0;always #5 clk=~clk;
reg rst=1,update=0,ready=1;reg[209:0]points=0;
wire valid,blocked;wire[7:0]cmd,sel;wire[15:0]value,edit_value;
wire[1:0]page;wire[2:0]cat,item;wire[5:0]note;wire[9:0]x,y;
touch_menu #(.CLK_HZ(4000),.HOLD_MS(6)) dut(.clk(clk),.rst(rst),.update(update),.points(points),.cfg_ready(ready),.cfg_valid(valid),
 .cfg_cmd(cmd),.cfg_value(value),.cfg_note(),.page(page),.category(cat),.item(item),.note(note),.blocked(blocked),
 .a_n(16'd256),.d_n(16'd5127),.s_lv(16'd32768),.r_n(16'd10254),.cursor_x(x),.cursor_y(y),.selected_cmd(sel),.edit_value(edit_value));
integer writes=0,c,t,n,cols,rows;reg[7:0]last_cmd;reg[15:0]last_value;
always @(posedge clk)if(valid && ready)begin writes<=writes+1;last_cmd<=cmd;last_value<=value;end
task point(input integer px,py);begin
 @(negedge clk);points=0;points[20:0]={1'b1,10'(px),10'(py)};update=1;
 @(negedge clk);update=0;repeat(4)@(negedge clk);
end endtask
task lift;begin @(negedge clk);points=0;update=1;@(negedge clk);update=0;repeat(4)@(negedge clk);end endtask
task tap(input integer px,py);begin point(px,py);lift();end endtask
task corner_frame(input[4:0]mask);begin
 @(negedge clk);points=0;
 points[20:0]={mask[0],10'd32,10'd32};points[41:21]={mask[1],10'd32,10'd544};
 points[62:42]={mask[2],10'd992,10'd32};points[83:63]={mask[3],10'd992,10'd544};points[104:84]={mask[4],10'd512,10'd288};update=1;
 @(negedge clk);update=0;repeat(2)@(negedge clk);
end endtask
task enter_menu;begin repeat(12)corner_frame(15);end endtask
initial begin
 repeat(4)@(negedge clk);rst=0;
 point(950,550);if(page!=0)$fatal(1,"single corner entered");lift();
 repeat(8)corner_frame(7);if(page!=0)$fatal(1,"three corners entered");lift();
 corner_frame(15);lift();if(page!=0)$fatal(1,"short chord entered");
 repeat(12)corner_frame(31);if(page!=0)$fatal(1,"extra finger entered");lift();
 corner_frame(15);repeat(410)@(negedge clk);if(page!=0 || dut.corner_ms!=0)$fatal(1,"stale chord retained");
 corner_frame(15);if(page!=0)$fatal(1,"stale chord resumed early");lift();
 enter_menu();if(page!=1 || !blocked || last_cmd!=5)$fatal(1,"enter stop");
 point(300,350);if(page!=1)$fatal(1,"entry finger selected submenu");lift();
 tap(300,350);if(page!=2 || cat!=1)$fatal(1,"envelope category");
 tap(300,350);if(page!=3 || item!=1)$fatal(1,"attack editor");
 point(0,300);if(last_cmd!=8'h24 || last_value!=0)$fatal(1,"attack min");
 point(1023,300);if(last_value!=65535)$fatal(1,"attack max");lift();
 // Back twice, pitch category, choose note, then cents.
 tap(40,550);tap(40,550);tap(600,350);tap(100,350);
 point(470,220);if(note!=17)$fatal(1,"selected note %d",note);lift();
 tap(40,550);tap(300,350);point(0,300);
 if(last_cmd!=8'h30 || $signed(last_value)!=-200)$fatal(1,"cents min");
 point(1023,300);if(last_value!=200)$fatal(1,"cents max");lift();
 // Producer holds command and payload while decoder is servicing UART.
 ready=0;point(512,300);if(!valid || cmd!=8'h30 || $signed(value)!=0)$fatal(1,"pending");
 point(100,300);if(value!=0)$fatal(1,"payload overwritten under backpressure");
 ready=1;repeat(4)@(negedge clk);lift();
 tap(40,550);tap(600,350);
 point(0,300);if(last_cmd!=8'h23 || $signed(last_value)!=-3575)$fatal(1,"bend minimum");
 point(512,300);if(last_value!=0)$fatal(1,"bend centre");
 point(1023,300);if(last_value!=4013)$fatal(1,"bend maximum");lift();
 point(950,550);if(page!=0 || !blocked)$fatal(1,"exit quarantine");
 point(100,100);if(!blocked)$fatal(1,"drag after exit unmuted");lift();if(blocked)$fatal(1,"release quarantine");
 // Other multi-touch combinations cannot enter or operate menus.
 @(negedge clk);points[20:0]={1'b1,10'd950,10'd550};points[41:21]={1'b1,10'd100,10'd100};update=1;
 @(negedge clk);update=0;repeat(3)@(negedge clk);if(page!=0)$fatal(1,"multi-touch entered menu");
 lift();
 // Independent display-space fixtures. All card centres map to their labels;
 // the gutters and header title cannot silently choose another parameter.
 enter_menu();lift();
 tap(256,350);if(page!=1)$fatal(1,"column gutter accepted");
 tap(100,240);if(page!=1)$fatal(1,"row gutter accepted");
 tap(100,470);if(page!=1)$fatal(1,"title accepted");
 for(c=0;c<6;c=c+1)begin
  tap((c%4)*256+128,575-(c<4?232:440));
  if(page!=2 || cat!=c)$fatal(1,"category centre %d",c);
  cols=c==0?3:c==1?6:c==2?3:c==3?8:c==4?3:7;
  for(t=0;t<cols;t=t+1)begin
   tap((t%4)*256+128,575-(t<4?232:440));
   if(page!=3 || item!=t)$fatal(1,"item centre %d/%d",c,t);
   if(c==4 && t==2)begin
    for(n=0;n<4;n=n+1)begin
     tap(n*256+128,343);if(last_cmd!=8'h57 || last_value!=3-n)$fatal(1,"all-key choice %d",n);
    end
   end
   if(c==2 && t==0)begin
    for(n=0;n<35;n=n+1)begin
     tap(80+(n%7)*144,575-(196+(4-n/7)*72));
     if(note!=n)$fatal(1,"note label centre %d got %d",n,note);
    end
   end
   if(c==1 && t==0)begin
    point(640,79);if(last_cmd!=8'h26 || last_value!=0)$fatal(1,"sustain handle bottom");
    point(640,334);if(last_value!=65535)$fatal(1,"sustain handle top");lift();
   end
   tap(40,550);
  end
  tap(40,550);
 end
 // Discrete timbres map to protocol values, ignore drags until release.
 tap(128,343);tap(128,343);
 for(t=0;t<4;t=t+1)begin
  tap(t*256+128,343);if(last_cmd!=1 || last_value!=t)$fatal(1,"timbre card %d",t);
 end
 // Upper and lower corners of the visible cards must both select.
 tap(16,431);if(last_value!=0)$fatal(1,"timbre exact upper-left border");
 tap(785,430);if(last_value!=3)$fatal(1,"timbre upper card edge");
 tap(239,256);if(last_value!=0)$fatal(1,"timbre lower card edge");
 point(128,343);point(896,343);if(last_value!=0)$fatal(1,"timbre drag changed selection");lift();
 tap(40,550);tap(40,550);
 tap(640,135);if(cat!=6 || page!=2)$fatal(1,"practice category");
 tap(128,343);if(page!=3 || item!=0)$fatal(1,"practice songs");
 tap(640,343);if(last_cmd!=8'h51 || last_value!=2)$fatal(1,"practice song selection");
 tap(40,550);tap(384,343);point(1023,300);
 if(last_cmd!=8'h52 || last_value!=240)$fatal(1,"practice tempo");lift();
 tap(40,550);tap(640,343);
 if(last_cmd!=8'h50 || last_value!=1 || page!=0)$fatal(1,"practice start and exit");
 $display("PASS touch menu: timed four-corner entry, stale/extra-finger rejection, named timbre buttons, 7 categories, 35 items, 21/28/35 simultaneous choices and stop, practice song/tempo/start, 35 note centres, gutters, sustain geometry, quarantine and arbitration");$finish;
end
initial begin #1000000;$fatal(1,"timeout");end
endmodule
