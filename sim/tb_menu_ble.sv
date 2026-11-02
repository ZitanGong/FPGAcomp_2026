`timescale 1ns/1ps
module tb_menu_ble;
reg clk=0,rst=1,rx=1;always #5 clk=~clk;
reg local_valid=0;reg[7:0]local_cmd=0;reg[15:0]local_value=0;reg[5:0]local_note=14;
wire ready,tx,nwe,en;wire[5:0]ni,nq;wire signed[15:0]nc,nread;wire[314:0]offsets;wire[15:0]a,d,s,r;wire[7:0]b;wire bv;
wire[1:0]snapshot;
natural35_ble_link #(.CLK_HZ(1000000),.BAUD(10000),.MATRIX_EN(1),.FX_EN(1),.REVERB_EN(1),.LOCAL_UI(1)) dut(
 .clk(clk),.rst(rst),.uart_rx_i(rx),.uart_tx_o(tx),.local_valid(local_valid),.local_ready(ready),.local_cmd(local_cmd),.local_value(local_value),.local_note(local_note),
 .note_we(nwe),.note_index(ni),.note_cents(nc),.note_query(nq),.note_read(nread),.demo_enable(en),.demo_a(a),.demo_d(d),.demo_s(s),.demo_r(r),
 .stat_timbre(2'd1),.stat_volume(3'd5),.stat_auto(1'b0),.stat_paused(1'b0),.stat_song(1'b0),.stat_keys(21'd0),.stat_elapsed(20'd0),
 .spec_ack(1'b0),.spec_data(8'd0),.stat_expression(1'b0),.stat_expression_active(1'b0),.stat_matrix_layout(2'd1),.stat_matrix_active(1'b1),
 .stat_matrix_keys(35'd0),.stat_matrix_voices(6'd0),.stat_matrix_waiting(6'd0),.stat_matrix_playing(35'd0),.stat_matrix_expression_keys(35'd0),
 .stat_fx_active(1'b0),.stat_fx_overrun(1'b0),.stat_fx_delay(14'd5127),.stat_fx_wet(16'd8192),.stat_rv_active(1'b0),.stat_rv_overrun(1'b0),.stat_rv_wet(16'd8192),.stat_rv_decay(2'd2),.stat_rv_damping(2'd1),
 .menu_page(2'd3),.menu_category(3'd2),.menu_item(3'd1),.menu_note(6'd14),.note_snapshot(snapshot));
natural35_note_tuning tuning(.clk(clk),.rst(rst),.we(nwe),.index(ni),.cents(nc),.read_index(nq),.read_cents(nread),.offsets(offsets),.ui_index(6'd14),.ui_cents(),.snapshot_action(snapshot));
uart_rx #(.CLK_HZ(1000000),.BAUD(10000)) monitor(clk,rst,tx,b,bv);
function[7:0]crc8(input[7:0]c,input[7:0]v);integer k;begin crc8=c^v;for(k=0;k<8;k=k+1)crc8=crc8[7]?(crc8<<1)^8'h07:crc8<<1;end endfunction
task byte_tx(input[7:0]v);integer k;begin rx=0;repeat(100)@(negedge clk);for(k=0;k<8;k=k+1)begin rx=v[k];repeat(100)@(negedge clk);end rx=1;repeat(100)@(negedge clk);end endtask
task command(input[7:0]cmd,input integer len,input[23:0]data);integer k;reg[7:0]crc,v;begin crc=crc8(crc8(0,cmd),len);byte_tx(165);byte_tx(cmd);byte_tx(len);for(k=0;k<len;k=k+1)begin v=data>>(8*k);crc=crc8(crc,v);byte_tx(v);end byte_tx(crc);repeat(20)@(negedge clk);end endtask
task local_write(input[7:0]cmd,input[15:0]value);begin @(negedge clk);local_valid=1;local_cmd=cmd;local_value=value;while(!ready)@(negedge clk);@(negedge clk);local_valid=0;repeat(10)@(negedge clk);end endtask
integer state=0,len=0,idx=0,replies=0;reg[7:0]cmd,crc,bytes[0:63];
always @(posedge clk)if(bv)case(state)
 0:if(b==165)state=1;
 1:begin cmd=b;crc=crc8(0,b);state=2;end
 2:begin len=b;crc=crc8(crc,b);idx=0;state=len==0?4:3;end
 3:begin bytes[idx]=b;crc=crc8(crc,b);idx=idx+1;if(idx==len)state=4;end
 4:begin if(crc!==b)$fatal(1,"TX CRC");if(cmd==8'h8a)begin
   if(len!=10 || bytes[0]!=1 || bytes[1]!=3 || bytes[6]!=3 || bytes[7]!=2 || bytes[8]!=1 || bytes[9]!=14)$fatal(1,"menu telemetry");
   if(bytes[2]==14 && {bytes[4],bytes[3]}==200)replies=replies+1;
  end state=0;end
endcase
initial begin
 repeat(8)@(negedge clk);rst=0;
 local_write(8'h23,4013);if(!en || dut.demo_bend!=4013)$fatal(1,"local bend enable");
 local_write(8'h22,0);if(en || dut.demo_bend!=0)$fatal(1,"disable resets bend");
 local_write(8'h24,1234);if(!en || a!=1234)$fatal(1,"local ADSR endian/enable");
 local_write(8'h30,200);if(nread!=200)$fatal(1,"local cents");
 command(8'h47,1,14);repeat(100000)@(negedge clk);if(replies==0)$fatal(1,"no tuning readback");
 command(8'h30,3,{16'hff38,8'd15});command(8'h47,1,15);if(nread!=-200)$fatal(1,"BLE signed cents");
 command(8'h30,3,{16'd201,8'd15});if(nread!=-200)$fatal(1,"range accepted");
 local_write(8'h31,5);local_write(8'h24,4321);local_write(8'h31,6);if(a!=1234 || !en)$fatal(1,"snapshot");
 // UART decoder wins this fabric-cycle collision; local valid is retained.
 @(negedge clk);force dut.rx_exec=1;force dut.rx_cmd=8'h24;force dut.rx_len=2;force dut.rx_data=32'h0000e110;
 local_valid=1;local_cmd=8'h25;local_value=321;
 @(negedge clk);if(ready || !dut.control_valid || dut.control_local || dut.control_cmd!=8'h24)$fatal(1,"UART priority at packet stage");
 release dut.rx_exec;release dut.rx_cmd;release dut.rx_len;release dut.rx_data;
 @(negedge clk);if(a!=4321)$fatal(1,"UART priority commit after one packet stage");
 @(negedge clk);local_valid=0;repeat(4)@(negedge clk);if(d!=321)$fatal(1,"local retry");
 $display("PASS menu/BLE: shared state, signed tuning, real UART CRC/readback, presets, collision arbitration");$finish;
end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
