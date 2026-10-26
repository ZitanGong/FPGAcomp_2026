`timescale 1ns/1ps
module tb_natural35_wave_pair;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,en_a=0,en_b=0;
 reg[11:0]addr_a=0,addr_b=0;
 wire signed[15:0]qa,qb,sa,sb,unused_a,unused_b;
 natural35_wave_pair pair(clk,en_a,en_b,addr_a,addr_b,qa,qb);
 natural35_wave_rom a(clk,en_a,addr_a,unused_a,sa);
 natural35_wave_rom b(clk,en_b,addr_b,unused_b,sb);
 always #5 clk=~clk;
 integer i,j,checks=0;
 task check;
 begin
  @(posedge clk);#1;
  if(qa!==sa || qb!==sb)$fatal(1,"wave pair mismatch a=%h/%h b=%h/%h en=%b%b addr=%h/%h",qa,sa,qb,sb,en_a,en_b,addr_a,addr_b);
  checks=checks+2;@(negedge clk);
 end endtask
 initial begin
  repeat(3)@(negedge clk);
  en_a=1;en_b=1;check;
  for(i=0;i<4096;i=i+1)begin
   addr_a=i;addr_b=4095-i;en_a=1;en_b=1;check;
  end
  for(i=0;i<4096;i=i+1)begin
   addr_a=(i*1367+103)&4095;addr_b=(i*719+311)&4095;
   en_a=(i%5)!=0;en_b=(i%7)!=0;check;
   if(i%31==0)begin en_a=0;en_b=0;addr_a=~addr_a;addr_b=~addr_b;repeat(3)check;end
  end
  for(j=0;j<4;j=j+1)for(i=0;i<1024;i=i+1)begin
   addr_a={j[1:0],i[9:0]};addr_b={j[1:0],(10'd1023-i[9:0])};
   en_a=i[0];en_b=!i[0];check;
  end
  $display("PASS wave pair: %0d port comparisons, all addresses, independent enable holds, single-cycle vendor DPB",checks);
  $finish;
 end
endmodule
