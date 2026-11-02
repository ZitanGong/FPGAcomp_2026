`timescale 1ns/1ps
module tb_performance_recorder #(parameter N=4096);
 reg clk=0;always #5 clk=~clk;
 reg rst=1,valid=0,start=0,stop=0,read_request=0,take=0;
 reg signed[15:0]pcm=0;reg[15:0]token=16'h4531,read_id=16'h4531;
 reg[17:0]read_offset=0;reg[6:0]read_index=0;
 wire[7:0]data;wire ready,changed;wire[15:0]id;wire[17:0]offset;wire[6:0]count;wire[191:0]status;
 performance_recorder #(.MAX_SAMPLES(N)) dut(clk,rst,pcm,valid,start,stop,token,
  read_request,read_id,read_offset,take,read_index,data,ready,id,offset,count,status,changed);
 reg[15:0]samples[0:N*4-1];integer n,j,f,filtered;reg[31:0]final_crc;reg[191:0]held;
 task cycle;begin @(negedge clk);end endtask
 task command_start;begin cycle();start=1;cycle();start=0;end endtask
 task request(input integer at);begin cycle();read_offset=at;read_request=1;cycle();read_request=0;repeat(3)cycle();end endtask
 initial begin
  $readmemh("sim_out/recording/input.hex",samples);
  f=$fopen("sim_out/recording/capture.hex","w");filtered=$fopen("sim_out/recording/filtered.hex","w");
  repeat(5)cycle();rst=0;command_start();
  if(status[23:16]!=1)$fatal(1,"start not acknowledged");
  for(n=0;n<N*4;n=n+1)begin cycle();pcm=samples[n];valid=1;cycle();valid=0;repeat(14)cycle();end
  repeat(100)cycle();
  if(status[23:16]!=2 || status[95:64]!=N || status[127:96]!=N/2)$fatal(1,"capacity finalization: %h",status);
  final_crc=status[159:128];held=status;
  command_start();repeat(10)cycle();if(status!==held)$fatal(1,"duplicate start replaced recording");
  read_id=16'hffff;request(0);if(ready)$fatal(1,"wrong recording id accepted");read_id=token;
  request(N/2);if(ready)$fatal(1,"out of range accepted");
  for(n=0;n<N/2;n=n+64)begin
   request(n);if(!ready || id!=token || offset!=n || count!=64)$fatal(1,"chunk header");
   for(j=0;j<count;j=j+1)begin read_index=j;repeat(3)cycle();$fdisplay(f,"%02x",data);end
   if(status!==held)$fatal(1,"readback modified recording");
   take=1;cycle();take=0;cycle();if(ready)$fatal(1,"consume chunk");
  end
  $fclose(f);$fclose(filtered);f=$fopen("sim_out/recording/metadata.txt","w");$fdisplay(f,"%08x",final_crc);$fclose(f);
  // Stop an odd-length recording and flush its final half byte exactly once.
  token=16'h4532;command_start();
  for(n=0;n<20;n=n+1)begin cycle();pcm=8192;valid=1;cycle();valid=0;repeat(14)cycle();end
  stop=1;cycle();stop=0;repeat(80)cycle();
  if(status[23:16]!=2 || status[95:64]!=5 || status[127:96]!=3)$fatal(1,"odd stop did not flush");
  rst=1;cycle();rst=0;repeat(5)cycle();if(status[23:16]!=0 || ready)$fatal(1,"reset leaked old data");
  $display("PASS recording: all actual filtered samples, full readback, idempotency, invalid requests, odd stop, reset");$finish;
 end
 always @(posedge clk)if(dut.encode_valid && token==16'h4531)$fdisplay(filtered,"%04x",dut.encode_sample);
 initial begin #(N*1500);$fatal(1,"timeout");end
endmodule
