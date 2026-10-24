`timescale 1ns/1ps
module tb_natural35_extra_config;
reg clk=0,rst=1,en=0;always #5 clk=~clk;
reg[5:0]addr=0;wire[207:0]q;reg[207:0]expected=0,mem[0:63];integer i;
natural35_extra_config_rom dut(clk,rst,en,addr,q);
always @(posedge clk)if(rst)expected<=0;else if(en)expected<=mem[addr];
initial begin
 $readmemh("rom/natural35_extra_piano.hex",mem);
 for(i=0;i<1024;i=i+1)begin
  @(negedge clk);rst=i<4 || i==512;en=i<256 || i%3!=0;addr=i%64;
  @(posedge clk);#1;if(q!==expected)$fatal(1,"extra parameter changed addr%0d",addr);
 end
 $display("PASS natural35 extra_config:64 addresses,all208 bits,reset/enable/hold exact");$finish;
end
endmodule
