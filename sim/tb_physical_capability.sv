`timescale 1ns/1ps
module tb_physical_capability;
reg clk=0,rst=1,rx=1;always #5 clk=~clk;
wire tx,en;wire signed[15:0]bend;wire[15:0]a,d,s,r,bad;
wire[7:0]byte_rx;wire valid;integer replies=0;
natural35_ble_link #(.CLK_HZ(1000000),.BAUD(10000),.MATRIX_EN(1),.PHYSICAL_SEMITONES(1)) dut(
.clk(clk),.rst(rst),.uart_rx_i(rx),.uart_tx_o(tx),.demo_enable(en),.demo_bend(bend),.demo_a(a),.demo_d(d),.demo_s(s),.demo_r(r),.dbg_bad_frames(bad),
.stat_timbre(2'd1),.stat_volume(3'd2),.stat_auto(1'b0),.stat_paused(1'b0),.stat_song(1'b0),.stat_keys(21'd0),.stat_elapsed(20'd0),.spec_ack(1'b0),.spec_data(8'd0),.stat_expression(1'b0),.stat_expression_active(1'b0),.stat_matrix_layout(2'd1),.stat_matrix_active(1'b1),.stat_matrix_keys(35'd0),.stat_matrix_voices(6'd0),.stat_matrix_waiting(6'd0));
uart_rx #(.CLK_HZ(1000000),.BAUD(10000)) monitor(clk,rst,tx,byte_rx,valid);
function[7:0]crc8(input[7:0]c,input[7:0]b);integer k;begin crc8=c^b;for(k=0;k<8;k=k+1)crc8=crc8[7]?(crc8<<1)^8'h07:crc8<<1;end endfunction
task byte_tx(input[7:0]b);integer k;begin rx=0;repeat(100)@(negedge clk);for(k=0;k<8;k=k+1)begin rx=b[k];repeat(100)@(negedge clk);end rx=1;repeat(100)@(negedge clk);end endtask
task command(input[7:0]cmd,input integer len,input[15:0]data,input corrupt);integer k;reg[7:0]crc,b;begin crc=crc8(crc8(0,cmd),len);byte_tx(165);byte_tx(cmd);byte_tx(len);for(k=0;k<len;k=k+1)begin b=data>>(8*k);crc=crc8(crc,b);byte_tx(b);end byte_tx(crc^corrupt);repeat(20)@(negedge clk);end endtask
integer state=0,len=0,idx=0;reg[7:0]cmd,crc,bytes[0:63];reg final_check=0;
always @(posedge clk)if(valid)begin
case(state)
0:if(byte_rx==165)state=1;
1:begin cmd=byte_rx;crc=crc8(0,byte_rx);state=2;end
2:begin len=byte_rx;crc=crc8(crc,byte_rx);idx=0;state=len==0?4:3;end
3:begin bytes[idx]=byte_rx;crc=crc8(crc,byte_rx);idx=idx+1;if(idx==len)state=4;end
4:begin
 if(crc!==byte_rx)$fatal(1,"TX CRC");
 if(cmd==134)begin
  if(len!=22||bytes[0]!=5||!bytes[2][2])$fatal(1,"physical half-tone capability");
  if(final_check&&bytes[11]==1&&{bytes[13],bytes[12]}==16'd4013&&{bytes[15],bytes[14]}==16'd1234&&{bytes[17],bytes[16]}==16'd65535&&{bytes[19],bytes[18]}==16'd32768&&{bytes[21],bytes[20]}==16'd2000)replies=replies+1;
 end
 state=0;
end
endcase end
initial begin
repeat(6)@(negedge clk);rst=0;if(en!==0||bend!==0)$fatal(1,"reset");
command(36,2,1234,0);if(a!=1234)$fatal(1,"A endian");
command(37,2,65535,0);command(38,2,32768,0);command(39,2,2000,0);
command(36,2,0,1);if(a!=1234||bad!=1)$fatal(1,"bad CRC");
command(36,1,0,0);if(a!=1234)$fatal(1,"bad length");
command(35,2,-3575,0);if(bend!=-3575)$fatal(1,"negative bend");
command(35,2,-3576,0);if(bend!=-3575)$fatal(1,"range lower");
command(35,2,4014,0);if(bend!=-3575)$fatal(1,"range upper");
command(35,2,4013,0);command(34,1,1,0);if(!en)$fatal(1,"enable");
final_check=1;command(67,0,0,0);repeat(100000)@(negedge clk);
if(replies==0)$fatal(1,"No matching serialized readback");
command(34,1,0,0);if(en||bend!=0)$fatal(1,"restore defaults");
$display("PASS physical capability UART: CRC/length/range/endian, enable/reset, serialized 22-byte parameter readback");$finish;
end
initial begin #5000000;$fatal(1,"timeout");end
endmodule
