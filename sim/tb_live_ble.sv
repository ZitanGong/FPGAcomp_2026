`timescale 1ns/1ps
module tb_live_ble;
reg clk=0,rst=1,rx=1;always #5 clk=~clk;
reg local_valid=0;reg[7:0]local_cmd=0;reg[15:0]local_value=0;reg[5:0]local_note=14;
wire ready,tx,nwe,en;wire[5:0]ni,nq;wire signed[15:0]nc,nread;wire[314:0]offsets;wire[15:0]a,d,s,r;wire[7:0]b;wire bv;
wire[1:0]snapshot,test_mode,test_selection;wire test_valid,test_changed;
wire[34:0]test_gate;wire[63:0]test_status;
reg signed[15:0]pcm=-16384;reg[2:0]div=0;integer samples=0,stops=0;
wire pv;wire[7:0]pc,pl;wire[95:0]pd;
always @(negedge clk)begin div=div+1'b1;if(div==0)begin pcm=(samples%128-64)*256;samples=samples+1;end end
always @(posedge clk)if(pv && pc==8'h50 && pl==1 && pd==0)stops=stops+1;
key_test_controller #(.CLK_HZ(1000000),.DURATION_MS(200)) test_control(clk,rst,test_valid,test_selection,test_mode,test_gate,test_status,test_changed);
natural35_ble_link #(.CLK_HZ(1000000),.BAUD(20000),.MATRIX_EN(1),.FX_EN(1),.REVERB_EN(1),.LOCAL_UI(1),.PRACTICE_EN(1),.LIVE_TOOLS(1)) dut(
 .clk(clk),.rst(rst),.uart_rx_i(rx),.uart_tx_o(tx),.local_valid(local_valid),.local_ready(ready),.local_cmd(local_cmd),.local_value(local_value),.local_note(local_note),
 .note_we(nwe),.note_index(ni),.note_cents(nc),.note_query(nq),.note_read(nread),.demo_enable(en),.demo_a(a),.demo_d(d),.demo_s(s),.demo_r(r),
 .stat_timbre(2'd1),.stat_volume(3'd5),.stat_auto(1'b0),.stat_paused(1'b0),.stat_song(1'b0),.stat_keys(21'd0),.stat_elapsed(20'd0),
 .spec_ack(1'b0),.spec_data(8'd0),.stat_expression(1'b0),.stat_expression_active(1'b0),.stat_matrix_layout(2'd1),.stat_matrix_active(1'b1),
 .stat_matrix_keys(35'd0),.stat_matrix_voices(6'd0),.stat_matrix_waiting(6'd0),.stat_matrix_playing(35'd0),.stat_matrix_expression_keys(35'd0),
 .stat_fx_active(1'b0),.stat_fx_overrun(1'b0),.stat_fx_delay(14'd5127),.stat_fx_wet(16'd8192),.stat_rv_active(1'b0),.stat_rv_overrun(1'b0),.stat_rv_wet(16'd8192),.stat_rv_decay(2'd2),.stat_rv_damping(2'd1),
 .menu_page(2'd3),.menu_category(3'd2),.menu_item(3'd1),.menu_note(6'd14),.note_snapshot(snapshot),
 .test_valid(test_valid),.test_selection(test_selection),.test_changed(test_changed),.test_status(test_status),.live_pcm(pcm),.live_valid(div==0),
 .practice_valid(pv),.practice_cmd(pc),.practice_len(pl),.practice_data(pd),.practice_changed(1'b0),.practice_status(160'd0));
natural35_note_tuning tuning(.clk(clk),.rst(rst),.we(nwe),.index(ni),.cents(nc),.read_index(nq),.read_cents(nread),.offsets(offsets),.ui_index(6'd14),.ui_cents(),.snapshot_action(snapshot));
uart_rx #(.CLK_HZ(1000000),.BAUD(20000)) monitor(clk,rst,tx,b,bv);
function[7:0]crc8(input[7:0]c,input[7:0]v);integer k;begin crc8=c^v;for(k=0;k<8;k=k+1)crc8=crc8[7]?(crc8<<1)^8'h07:crc8<<1;end endfunction
task byte_tx(input[7:0]v);integer k;begin rx=0;repeat(50)@(negedge clk);for(k=0;k<8;k=k+1)begin rx=v[k];repeat(50)@(negedge clk);end rx=1;repeat(50)@(negedge clk);end endtask
task command(input[7:0]cmd,input integer len,input[23:0]data);integer k;reg[7:0]crc,v;begin crc=crc8(crc8(0,cmd),len);byte_tx(165);byte_tx(cmd);byte_tx(len);for(k=0;k<len;k=k+1)begin v=data>>(8*k);crc=crc8(crc,v);byte_tx(v);end byte_tx(crc);repeat(20)@(negedge clk);end endtask
task local_write(input[7:0]cmd,input[15:0]value);begin @(negedge clk);local_valid=1;local_cmd=cmd;local_value=value;while(!ready)@(negedge clk);@(negedge clk);local_valid=0;repeat(10)@(negedge clk);end endtask
integer state=0,len=0,idx=0,replies=0,frames=0,chunk=0,seq=0,base=0,j,diag=0;
reg[7:0]cmd,crc,bytes[0:63];
always @(posedge clk)if(bv)case(state)
 0:if(b==165)state=1;
 1:begin cmd=b;crc=crc8(0,b);state=2;end
 2:begin len=b;crc=crc8(crc,b);idx=0;state=len==0?4:3;end
 3:begin bytes[idx]=b;crc=crc8(crc,b);idx=idx+1;if(idx==len)state=4;end
 4:begin
  if(crc!==b)$fatal(1,"TX CRC %h",cmd);
  if(cmd==8'h8c)begin
   if(len!=8 || bytes[0]!=1 || bytes[1]!=3 || bytes[2]>3 || bytes[7]!=0)$fatal(1,"capabilities");
   if(bytes[5]!=(bytes[2]==0?0:bytes[2]==1?35:bytes[2]==2?28:21))$fatal(1,"key count");diag=diag+1;
  end
  if(cmd==8'h8d)begin
   if(len!=36 || bytes[0]!=1 || bytes[2]!=chunk || bytes[3]!=4)$fatal(1,"XY chunk header %d",chunk);
   if(chunk==0)begin seq=bytes[1];base=bytes[4];end
   if(seq!=bytes[1])$fatal(1,"torn XY sequence");
   for(j=0;j<16;j=j+1)begin
    if(bytes[4+j*2]!==((base+(chunk*16+j)*8)&255) || bytes[5+j*2]!==((bytes[4+j*2]-32)&255))
     $fatal(1,"PCM byte order/delay: chunk=%d point=%d x=%d y=%d base=%d",chunk,j,bytes[4+j*2],bytes[5+j*2],base);
   end
   chunk=(chunk+1)%4;if(chunk==0)frames=frames+1;
  end
  state=0;
 end
endcase
integer k,before_frames;
initial begin
 repeat(8)@(negedge clk);rst=0;
 command(8'h58,0,0);repeat(20000)@(negedge clk);if(diag==0)$fatal(1,"no capability response");
 for(k=1;k<=3;k=k+1)begin
  command(8'h57,1,k);repeat(21000)@(negedge clk);
  if(test_mode!=k || dut.matrix_layout!=k || test_gate!==(k==1?35'h7ffffffff:k==2?35'h7ffffff80:35'h00fffff80))$fatal(1,"all keys UART %d",k);
 end
 if(stops!=3)$fatal(1,"full keys must stop offline practice");
 command(8'h57,1,4);if(test_mode!=3)$fatal(1,"invalid test mode accepted");
 command(8'h57,0,0);if(test_mode!=3)$fatal(1,"invalid test length accepted");
 command(8'h57,1,0);if(test_mode!=0 || test_gate!=0)$fatal(1,"explicit stop");
 local_write(8'h57,1);repeat(21000)@(negedge clk);if(test_gate!=35'h7ffffffff)$fatal(1,"local all keys");
 command(8'h05,0,0);if(test_mode!=0 || test_gate!=0)$fatal(1,"global stop");
 command(8'h59,1,1);wait(frames>=2);command(8'h59,1,0);
 repeat(25000)@(negedge clk);before_frames=frames;repeat(200000)@(negedge clk);
 if(frames!=before_frames || chunk!=0)$fatal(1,"unsubscribe did not drain coherently");
 $display("PASS live BLE: real UART/CRC, all layouts/local control, practice cancellation, diagnostics, %d coherent actual-PCM frames, unsubscribe",frames);$finish;
end
initial begin #20000000;$fatal(1,"timeout");end
endmodule
