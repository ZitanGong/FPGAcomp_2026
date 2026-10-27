`timescale 1ns/1ps
module tb_reverb_ble;
reg clk=0,rst=1,rx=1;always #5 clk=~clk;
wire ren,ractive;wire[15:0]rwet;integer rreplies=0;
wire[1:0]rdecay,rdamping;integer extra_replies=0;
wire tx,en;wire[13:0]delay;wire[15:0]fb,wet,bad;
wire[7:0]b;wire bv;integer replies=0;reg check_final=0;
natural35_ble_link #(.CLK_HZ(1000000),.BAUD(10000),.FX_EN(1),.REVERB_EN(1)) dut(
.clk(clk),.rst(rst),.uart_rx_i(rx),.uart_tx_o(tx),
.rv_enable(ren),.rv_wet(rwet),.stat_rv_active(1'b0),.stat_rv_overrun(1'b1),.stat_rv_wet(16'd123),
.rv_decay(rdecay),.rv_damping(rdamping),.stat_rv_decay(2'd3),.stat_rv_damping(2'd2),
.fx_enable(en),.fx_delay(delay),.fx_feedback(fb),.fx_wet(wet),.dbg_bad_frames(bad),
.stat_fx_active(1'b0),.stat_fx_overrun(1'b1),.stat_fx_delay(14'd7),.stat_fx_wet(16'd321),
.stat_timbre(2'd0),.stat_volume(3'd0),.stat_auto(1'b0),.stat_paused(1'b0),.stat_song(1'b0),
.stat_keys(21'd0),.stat_elapsed(20'd0),.spec_ack(1'b0),.spec_data(8'd0),
.stat_expression(1'b0),.stat_expression_active(1'b0),.stat_matrix_layout(2'd1),
.stat_matrix_active(1'b0),.stat_matrix_keys(35'd0),.stat_matrix_voices(6'd0),.stat_matrix_waiting(6'd0));
uart_rx #(.CLK_HZ(1000000),.BAUD(10000)) mon(clk,rst,tx,b,bv);
function[7:0]crc8(input[7:0]c,input[7:0]d);integer k;begin crc8=c^d;for(k=0;k<8;k=k+1)crc8=crc8[7]?(crc8<<1)^7:crc8<<1;end endfunction
task byte_tx(input[7:0]d);integer k;begin rx=0;repeat(100)@(negedge clk);for(k=0;k<8;k=k+1)begin rx=d[k];repeat(100)@(negedge clk);end rx=1;repeat(100)@(negedge clk);end endtask
task command(input[7:0]c,input integer n,input[15:0]d,input corrupt);integer k;reg[7:0]crc,v;begin
crc=crc8(crc8(0,c),n);byte_tx(165);byte_tx(c);byte_tx(n);
for(k=0;k<n;k=k+1)begin v=d>>(8*k);crc=crc8(crc,v);byte_tx(v);end
byte_tx(crc^corrupt);repeat(20)@(negedge clk);end endtask
integer state=0,len=0,idx=0;reg[7:0]cmd,crc,data[0:63];
always @(posedge clk)if(bv)begin
case(state)
0:if(b==165)state=1;
1:begin cmd=b;crc=crc8(0,b);state=2;end
2:begin len=b;idx=0;crc=crc8(crc,b);state=len==0?4:3;end
3:begin data[idx]=b;idx=idx+1;crc=crc8(crc,b);if(idx==len)state=4;end
4:begin
 if(b!==crc)$fatal(1,"serialized CRC");
 if(cmd==8'h88)begin
  if(len!=8 || data[0]!=1 || data[1]!=1 || data[3]!=2 || {data[7],data[6]}!=123)$fatal(1,"reverb readback format");
  if(check_final && data[2]==1 && {data[5],data[4]}==32768)rreplies=rreplies+1;
 end
 if(cmd==8'h89)begin
  if(len!=8 || data[0]!=1 || data[1]!=1 || data[4]!=3 || data[5]!=2 || data[6]!=4 || data[7]!=0)$fatal(1,"extra readback format");
  if(check_final && data[2]==3 && data[3]==2)extra_replies=extra_replies+1;
 end
 if(cmd==8'h87)begin
  if(len!=14 || data[0]!=1 || data[1]!=3)$fatal(1,"FX capability/version");
  // Hardware-status inputs deliberately differ from requested values.
  if(data[3]!=2 || {data[11],data[10]}!=7 || {data[13],data[12]}!=321)$fatal(1,"actual status not preserved");
  if(check_final && data[2]==1 && {data[5],data[4]}==12817 &&
     {data[7],data[6]}==24576 && {data[9],data[8]}==32768)replies=replies+1;
 end
 state=0;
end
endcase end
initial begin
 repeat(6)@(negedge clk);rst=0;
 if(en!==0 || delay!=5127 || fb!=8192 || wet!=8192)$fatal(1,"reset defaults");
 if(ren!==0 || rwet!=8192)$fatal(1,"room defaults");
 if(rdecay!=2 || rdamping!=1)$fatal(1,"room decay/damping defaults");
 command('h2e,1,3,0);command('h2f,1,2,0);
 command('h2e,1,4,0);command('h2e,0,0,0);command('h2e,2,0,0);
 command('h2f,1,3,0);command('h2f,0,0,0);command('h2f,2,0,0);
 if(rdecay!=3 || rdamping!=2)$fatal(1,"room extra commands/range/length");
 command('h2c,1,1,0);if(!ren)$fatal(1,"room enable");
 command('h2c,1,2,0);command('h2c,0,0,0);command('h2c,2,0,0);if(!ren)$fatal(1,"room invalid mode/length");
 command('h2d,2,0,0);if(rwet!=0)$fatal(1,"room minimum");
 command('h2d,2,32768,0);if(rwet!=32768)$fatal(1,"room max endian");
 command('h2d,2,32769,0);command('h2d,1,0,0);command('h2d,0,0,0);if(rwet!=32768)$fatal(1,"room bounds/length");
 command('h28,1,1,0);if(!en)$fatal(1,"enable");
 command('h28,1,2,0);command('h28,1,3,0);if(!en)$fatal(1,"unsupported modes");
 command('h28,0,0,0);command('h28,2,0,0);if(!en)$fatal(1,"mode length");
 command('h29,2,1,0);if(delay!=1)$fatal(1,"minimum delay");
 command('h29,2,0,0);if(delay!=1)$fatal(1,"zero delay rejected");
 command('h29,2,12817,0);if(delay!=12817)$fatal(1,"max delay endian");
 command('h29,2,12818,0);command('h29,2,65535,0);command('h29,1,7,0);if(delay!=12817)$fatal(1,"delay bounds/length");
 command('h2a,2,0,0);if(fb!=0)$fatal(1,"zero feedback");
 command('h2a,2,24576,0);command('h2a,2,24577,0);if(fb!=24576)$fatal(1,"feedback boundary");
 command('h2b,2,0,0);if(wet!=0)$fatal(1,"zero wet");
 command('h2b,2,32768,0);command('h2b,2,32769,0);if(wet!=32768)$fatal(1,"wet boundary");
 command('h28,1,0,1);if(!en||bad!=1)$fatal(1,"bad CRC mutated state");
 command('h2c,1,0,1);if(!ren||bad!=2)$fatal(1,"room CRC");
 command('h2e,1,0,1);command('h2f,1,0,1);if(rdecay!=3 || rdamping!=2 || bad!=4)$fatal(1,"extra CRC");
 check_final=1;command('h45,0,0,0);command('h46,0,0,0);command('h44,0,0,0);repeat(100000)@(negedge clk);
 if(replies==0 || rreplies==0 || extra_replies==0)$fatal(1,"no complete requested/actual readback");
 command('h28,1,0,0);if(en)$fatal(1,"disable");
 command('h2c,1,0,0);if(ren)$fatal(1,"room disable");
 $display("PASS reverb UART: CRC, length, endian, range, unsupported modes, requested/actual serialized readback");$finish;
end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
