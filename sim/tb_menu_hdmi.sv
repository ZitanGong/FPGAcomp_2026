`timescale 1ns/1ps
module tb_menu_hdmi;
reg clk=0,rst=1;always #5 clk=~clk;reg[13:0]x=0,y=0;reg[1:0]page=2;reg[2:0]cat=1,item=0;reg[15:0]value=312;
wire[23:0]color;wire region;reg[205:0]practice_data=0;
touch_menu_hdmi dut(clk,rst,x,y,page,cat,item,6'd14,value,10'd300,10'd300,16'd16000,16'd24000,16'd40000,16'd50000,color,region,practice_data);
integer fd,p;
task render(input[1:0]pg,input[1023:0]file);begin
 page=pg;fd=$fopen(file,"wb");$fwrite(fd,"P6\n1280 720\n255\n");
 for(p=0;p<1280*720+7;p=p+1)begin
  @(negedge clk);x=p%1280;y=p/1280;
  @(posedge clk);#1;if(p>=7)begin
   if(!region)$fatal(1,"menu region pipeline");
   if(^color===1'bx)$fatal(1,"unknown pixel %d",p);
   $fwrite(fd,"%c%c%c",color[23:16],color[15:8],color[7:0]);
  end
 end
 $fclose(fd);
end endtask
initial begin repeat(10)@(negedge clk);rst=0;
 render(2,"sim_out/touch-menu/hdmi-envelope-menu.ppm");
 render(3,"sim_out/touch-menu/hdmi-envelope-edit.ppm");
 render(1,"sim_out/touch-menu/hdmi-settings.ppm");
 cat=2;render(3,"sim_out/touch-menu/hdmi-notes.ppm");
 item=1;value=-125;render(3,"sim_out/touch-menu/hdmi-cents.ppm");
 cat=6;item=0;value=2;render(3,"sim_out/touch-menu/hdmi-practice-songs.ppm");
 practice_data[205:46]=0;practice_data[54]=1;practice_data[70+:8]=120;
 practice_data[158+:2]=2;practice_data[166+:3]=3;
 practice_data[21+:21]=21'h4001;practice_data[0+:21]=21'h4000;
 render(0,"sim_out/touch-menu/hdmi-practice.ppm");
 $display("PASS HDMI menu: 6451200 known pixels, eight-stage region alignment");$finish;
end
endmodule
