`timescale 1ns/1ps
module tb_matrix_ble;
 reg clk=0,rst=1,rx=1;always #5 clk=~clk;
 wire tx;wire[1:0]layout;wire[34:0]matrix_remote;wire[20:0]legacy_remote;
 wire[15:0]bad;wire[7:0]reply_byte;wire reply_valid;
 ble_link #(.CLK_HZ(1000000),.BAUD(10000),.GATE_TIMEOUT_MS(100),.SPEC_HZ(1),.EXPRESSION_EN(1),.MATRIX_EN(1)) dut(
  .clk(clk),.rst(rst),.uart_rx_i(rx),.uart_tx_o(tx),.remote_gate(legacy_remote),
  .stat_timbre(2'd1),.stat_volume(3'd3),.stat_auto(1'b0),.stat_paused(1'b0),.stat_song(1'b0),.stat_keys(21'd0),.stat_elapsed(20'd0),
  .spec_ack(1'b0),.spec_data(8'd0),.dbg_bad_frames(bad),.stat_expression(1'b0),.stat_expression_active(1'b0),
  .matrix_layout(layout),.matrix_remote(matrix_remote),.stat_matrix_layout(layout),.stat_matrix_active(1'b1),
  .stat_matrix_keys(35'h5fedcba98),.stat_matrix_voices(6'd32),.stat_matrix_waiting(6'd3));
 uart_rx #(.CLK_HZ(1000000),.BAUD(10000)) monitor(clk,rst,tx,reply_byte,reply_valid);
 function[7:0]crc8(input[7:0]c,input[7:0]b);integer k;begin crc8=c^b;for(k=0;k<8;k=k+1)crc8=crc8[7]?(crc8<<1)^8'h07:crc8<<1;end endfunction
 task byte_tx(input[7:0]b);integer k;begin rx=0;repeat(100)@(negedge clk);for(k=0;k<8;k=k+1)begin rx=b[k];repeat(100)@(negedge clk);end rx=1;repeat(100)@(negedge clk);end endtask
 task command(input[7:0]cmd,input integer len,input[47:0]data,input corrupt);integer k;reg[7:0]crc,b;begin
 crc=crc8(crc8(0,cmd),len);byte_tx(8'ha5);byte_tx(cmd);byte_tx(len);for(k=0;k<len;k=k+1)begin b=data>>(k*8);crc=crc8(crc,b);byte_tx(b);end byte_tx(crc^corrupt);repeat(20)@(negedge clk);end endtask
 integer state=0,length=0,index=0,replies=0;reg[7:0]cmd,crc,data[0:31];
 always @(posedge clk)if(reply_valid)begin
 case(state)
  0:if(reply_byte==165)state=1;
  1:begin cmd=reply_byte;crc=crc8(0,reply_byte);state=2;end
  2:begin length=reply_byte;crc=crc8(crc,reply_byte);index=0;state=length==0?4:3;end
  3:begin data[index]=reply_byte;crc=crc8(crc,reply_byte);index=index+1;if(index==length)state=4;end
  4:begin
   if(reply_byte!==crc)$fatal(1,"UART reply CRC mismatch");
   if(cmd==8'h86)begin
    if(length!=11 || data[0]!=1 || data[3]!=1 || data[4]!=32 || data[5]!=3 || data[6]!=8'h98 || data[7]!=8'hba || data[8]!=8'hdc || data[9]!=8'hfe || data[10]!=5)$fatal(1,"matrix telemetry byte order/count mismatch");
    replies=replies+1;
   end
   state=0;
  end
 endcase end
 initial begin
 repeat(5)@(negedge clk);rst=0;
 command(8'h20,1,1,0);if(layout!=1)$fatal(1,"layout command failed");
 command(8'h21,5,48'h000400000000,0);if(matrix_remote!==(35'd1<<34))$fatal(1,"high key bit lost");
 command(8'h21,5,0,1);if(matrix_remote!==(35'd1<<34) || bad!=1)$fatal(1,"bad CRC changed gate");
 command(8'h21,5,48'h00f800000000,0);if(matrix_remote!==(35'd1<<34))$fatal(1,"invalid high bits accepted");
 command(8'h21,4,0,0);if(matrix_remote!==(35'd1<<34))$fatal(1,"invalid length accepted");
 command(8'h11,1,2,0);if(layout!=1)$fatal(1,"reserved score opcode changed matrix");
 command(8'h20,1,3,0);if(layout!=1)$fatal(1,"invalid layout accepted");
 command(8'h20,1,2,0);if(matrix_remote!=0 || layout!=2)$fatal(1,"layout switch did not release");
 command(8'h21,5,48'h000100000000,0);if(matrix_remote!=0)$fatal(1,"4x8 accepted key 33");
 command(8'h21,5,48'h0000ffffffff,0);if(matrix_remote!==35'h0ffffffff)$fatal(1,"full32 state failed");
 repeat(101000)@(negedge clk);if(matrix_remote!=0)$fatal(1,"matrix lease failed to release");
 command(8'h0e,3,48'h000800,0);if(legacy_remote!=21'h800)$fatal(1,"legacy gate changed");
 command(8'h43,0,0,0);repeat(20000)@(negedge clk);if(replies<3)$fatal(1,"no real UART matrix telemetry");
 $display("PASS matrix BLE: real UART CRC, 35-bit endian, strict masks/length/layout, score namespace, mode release, timeout, legacy gates and 11-byte telemetry; %0d replies",replies);$finish;
 end
 initial begin #5000000;$fatal(1,"BLE timeout");end
endmodule
