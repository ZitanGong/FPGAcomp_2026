`timescale 1ns/1ps
module tb_natural35_meter_render;
reg clk=0,rst=1;always #10 clk=~clk;
reg[13:0]x=0,y=0;wire[23:0]color;wire region;
natural35_meter_hdmi d(clk,rst,x,y,6'd42,35'h400004001,color,region,35'h008000080);
integer f,i;reg[23:0]rgb;
initial begin
 f=$fopen("sim_out/natural35-v22/meter-preview.ppm","w");
 $fwrite(f,"P3\n1280 330\n255\n");
 repeat(4)@(negedge clk);rst=0;
 for(i=0;i<1280*330+7;i=i+1)begin
  x=i%1280;y=380+i/1280;@(negedge clk);
  if(i>=7)begin rgb=region?color:24'h080c12;$fwrite(f,"%0d %0d %0d\n",rgb[23:16],rgb[15:8],rgb[7:0]);end
 end
 $fclose(f);$display("PASS natural35 meter render");$finish;
end
endmodule
