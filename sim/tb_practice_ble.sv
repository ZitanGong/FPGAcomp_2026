`timescale 1ns/1ps
module tb_practice_ble;
reg clk=0,rst=1,rx=1;always #5 clk=~clk;
reg local_valid=0;reg[7:0]local_cmd=0;reg[15:0]local_value=0;reg[5:0]local_note=14;
wire ready,tx,nwe,en;wire[5:0]ni,nq;wire signed[15:0]nc,nread;wire[314:0]offsets;wire[15:0]a,d,s,r;wire[7:0]b;wire bv;
wire[1:0]snapshot;
wire pv,changed;wire[7:0]pc,pl;wire[95:0]pd;wire[159:0]ps;
practice_engine #(.CLK_HZ(1000000)) engine(.clk(clk),.rst(rst),.menu_block(1'b0),.actual(21'd0),
 .cmd_valid(pv),.cmd(pc),.cmd_len(pl),.cmd_data(pd),.status_changed(changed),.status(ps));

natural35_ble_link #(.CLK_HZ(1000000),.BAUD(10000),.MATRIX_EN(1),.FX_EN(1),.REVERB_EN(1),.LOCAL_UI(1),.PRACTICE_EN(1)) dut(
 .practice_valid(pv),.practice_cmd(pc),.practice_len(pl),.practice_data(pd),.practice_changed(changed),.practice_status(ps),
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
task command(input[7:0]cmd,input integer len,input[95:0]data);integer k;reg[7:0]crc,v;begin crc=crc8(crc8(0,cmd),len);byte_tx(165);byte_tx(cmd);byte_tx(len);for(k=0;k<len;k=k+1)begin v=data>>(8*k);crc=crc8(crc,v);byte_tx(v);end byte_tx(crc);repeat(20)@(negedge clk);end endtask
task local_write(input[7:0]cmd,input[15:0]value);begin @(negedge clk);local_valid=1;local_cmd=cmd;local_value=value;while(!ready)@(negedge clk);@(negedge clk);local_valid=0;repeat(10)@(negedge clk);end endtask
integer state=0,len=0,idx=0,replies=0;reg[7:0]cmd,crc,bytes[0:63];reg[159:0]latest;
always @(posedge clk)if(bv)case(state)
 0:if(b==165)state=1;
 1:begin cmd=b;crc=crc8(0,b);state=2;end
 2:begin len=b;crc=crc8(crc,b);idx=0;state=len==0?4:3;end
 3:begin bytes[idx]=b;crc=crc8(crc,b);idx=idx+1;if(idx==len)state=4;end
 4:begin if(crc!==b)$fatal(1,"TX CRC");if(cmd==8'h8b)begin
  if(len!=20 || bytes[0]!=1)$fatal(1,"practice telemetry size/version");
  for(idx=0;idx<20;idx=idx+1)latest[idx*8+:8]=bytes[idx];replies=replies+1;
 end state=0;end
endcase
function[15:0]crc16(input[15:0]c,input[7:0]d);integer i;reg[15:0]v;begin
 v=c^{d,8'd0};for(i=0;i<8;i=i+1)v=v[15]?(v<<1)^16'h1021:v<<1;crc16=v;end endfunction
reg[63:0]first,last;reg[15:0]check;integer k;
initial begin
 repeat(8)@(negedge clk);rst=0;first=(64'd1<<41)|(64'd1<<20);last=400;
 check=16'hffff;for(k=0;k<8;k=k+1)check=crc16(check,first>>(8*k));for(k=0;k<8;k=k+1)check=crc16(check,last>>(8*k));
 command('h48,0,0);repeat(50000)@(negedge clk);if(replies==0)$fatal(1,"missing practice capability");
 command('h53,8,{32'd0,8'h32,check,16'd120,16'd2,8'd1});
 command('h54,11,{8'd0,first,16'd0,8'h32});command('h54,11,{8'd0,last,16'd1,8'h32});
 command('h55,1,'h32);repeat(100000)@(negedge clk);
 if(!latest[10] || latest[55:40]!=2 || latest[79:72]!='h32 || latest[87:80]!=0)$fatal(1,"commit/readback %h",latest);
 command('h51,1,3);local_write('h52,180);if(engine.bpm!=180)$fatal(1,"local BPM endian");
 local_write('h50,1);if(!engine.active || dut.matrix_layout!=3 || !dut.cmd_stop && dut.expression_val)$fatal(1,"local start");
 command('h50,1,2);if(!engine.paused)$fatal(1,"UART pause");
 // Invalid outer frame CRC must never execute a stop command.
 byte_tx(165);byte_tx('h50);byte_tx(1);byte_tx(0);byte_tx(0);repeat(100)@(negedge clk);
 if(!engine.active)$fatal(1,"bad outer CRC executed");
 $display("PASS practice BLE: real UART, CRC8/CRC16, 11-byte payload, committed acknowledgement, local BPM/start, pause");$finish;
end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
