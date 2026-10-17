`timescale 1ns/1ps
module tb_i2c_recovery;
    reg clk=0,rst=1,go=0,rd=0;
    always #9.52381 clk=~clk;
    tri1 scl,sda;
    reg hold_scl=0,hold_sda=0,check_spike=0;
    assign scl=hold_scl ? 1'b0 : 1'bz;
    assign sda=hold_sda ? 1'b0 : 1'bz;
    wire busy,done,err,rx_v;
    wire [5:0] rx_idx;
    wire [7:0] rx_data;
    reg [7:0] received;
    i2c_reg #(.BUS_HZ(100000),.WAIT_N(2000)) dut(
        .clk(clk),.rst(rst),.go(go),.rd(rd),.addr(7'h5a),
        .reg_addr(8'h10),.wr_data(8'ha5),.rd_len(6'd1),
        .scl(scl),.sda(sda),.busy(busy),.done(done),.err(err),
        .rx_v(rx_v),.rx_idx(rx_idx),.rx_data(rx_data));
    mpr_model slave(scl,sda,1'b1);
    always @(posedge clk) if(rx_v) received<=rx_data;
    always @(negedge dut.sda_hi) if(check_spike) $fatal(1,"30 ns SDA spike reached protocol state machine");
    task start;
        input read_op;
        begin
            wait(!busy); @(negedge clk); rd=read_op; go=1;
            @(negedge clk); go=0;
        end
    endtask
    task read_good;
        begin
            start(1); @(posedge done); #1;
            if(err || received!==8'ha5) $fatal(1,"read failed after bus recovery: err=%b data=%h",err,received);
        end
    endtask
    integer i,pulses;
    initial begin
        repeat(8) @(negedge clk); rst=0;
        start(0); @(posedge done); #1;
        if(err || slave.mem[16]!==8'ha5) $fatal(1,"100 kHz write");
        read_good();
        check_spike=1;
        for(i=0;i<12;i=i+1) begin
            #(101+i*7); hold_sda=1; #30; hold_sda=0; #200;
        end
        check_spike=0; read_good();
        hold_scl=1; start(1); #10000; hold_scl=0;
        @(posedge done); #1;
        if(err || received!==8'ha5) $fatal(1,"finite clock stretching");
        hold_scl=1; start(1); @(posedge done); #1;
        if(!err || busy) $fatal(1,"stuck SCL did not time out");
        hold_scl=0; #1000; read_good();
        hold_sda=1; start(1);
        pulses=0;
        fork
            begin repeat(7) begin @(posedge scl); pulses=pulses+1; end hold_sda=0; end
            begin @(posedge done); #1; if(!err) $fatal(1,"bus clear not reported as failed transaction"); end
        join
        if(pulses!=7) $fatal(1,"missing bus recovery clocks");
        #1000; read_good();
        $display("PASS 52.5 MHz / 100 kHz I2C: transfer, spike filter, clock stretching, stuck SCL timeout, SDA bus clear and retry");
        $finish;
    end
    initial begin #10000000; $fatal(1,"I2C recovery timeout"); end
endmodule
