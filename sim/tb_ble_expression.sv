`timescale 1ns/1ps
module tb_ble_expression;
reg clk=0,rst=1,rx=1;always #10 clk=~clk;
wire set_expr,value;wire [20:0] remote;integer pulses=0;
ble_link #(.CLK_HZ(1000000),.BAUD(10000),.EXPRESSION_EN(1)) dut(
 .clk(clk),.rst(rst),.uart_rx_i(rx),.uart_tx_o(),.set_timbre(),.timbre_val(),.set_volume(),.volume_val(),
 .cmd_play(),.cmd_pause(),.cmd_stop(),.set_song(),.song_val(),.remote_gate(remote),
 .stat_timbre(2'd1),.stat_volume(3'd5),.stat_auto(1'b0),.stat_paused(1'b0),.stat_song(1'b0),
 .stat_keys(21'd0),.stat_elapsed(20'd0),.spec_idx(),.spec_req(),.spec_ack(1'b0),.spec_data(8'd0),
 .dbg_cmd(),.dbg_bad_frames(),.set_expression(set_expr),.expression_val(value),.stat_expression(1'b1),.stat_expression_active(1'b1));
always @(posedge clk)if(set_expr)pulses=pulses+1;
function [7:0] crc8(input [7:0] c,input [7:0] b);
 integer k;begin crc8=c^b;for(k=0;k<8;k=k+1)crc8=crc8[7] ? (crc8<<1)^8'h07 : crc8<<1;end
endfunction
task byte_tx(input [7:0] b);
 integer k;begin @(negedge clk);rx=0;repeat(100)@(negedge clk);
 for(k=0;k<8;k=k+1)begin rx=b[k];repeat(100)@(negedge clk);end
 rx=1;repeat(100)@(negedge clk);end
endtask
task command(input [7:0] cmd,input integer len,input [23:0] data,input bad);
 integer k;reg [7:0] c,b;
 begin c=crc8(crc8(0,cmd),len);byte_tx(8'ha5);byte_tx(cmd);byte_tx(len);
 for(k=0;k<len;k=k+1)begin b=data>>(8*k);c=crc8(c,b);byte_tx(b);end
 byte_tx(bad ? c^8'h80 : c);repeat(20)@(negedge clk);end
endtask
initial begin
 repeat(5)@(negedge clk);rst=0;
 command(8'h0f,1,1,0);if(value!==1 || pulses!=1)$fatal(1,"enable frame failed");
 command(8'h0f,1,0,0);if(value!==0 || pulses!=2)$fatal(1,"disable frame failed");
 command(8'h0f,1,2,0);command(8'h0f,2,1,0);command(8'h0f,1,1,1);
 if(pulses!=2 || value!==0)$fatal(1,"malformed mode frame changed state");
 command(8'h0e,3,24'h010203,0);if(remote!==21'h010203)$fatal(1,"old remote gate command regressed");
 if(dut.flags!==8'd28)$fatal(1,"capability/selected/active status bits wrong");
 rst=1;repeat(3)@(negedge clk);if(value!==0 || remote!==0)$fatal(1,"reset failed");
 $display("PASS BLE expression: actual UART/CRC, enable/disable, invalid length/value/CRC, legacy gates, status capability and reset");$finish;
end
endmodule
