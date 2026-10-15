`timescale 1ns/1ps
module tb_event_fifo;
    reg clk=0,rst=1;
    always #250 clk=~clk;
    reg [20:0] keys=0;
    wire tx;
    ble_link #(.CLK_HZ(2000000),.SPEC_HZ(1)) dut(
        .clk(clk),.rst(rst),.uart_rx_i(1'b1),.uart_tx_o(tx),
        .stat_timbre(2'd0),.stat_volume(3'd5),.stat_auto(1'b0),
        .stat_paused(1'b0),.stat_song(1'b0),.stat_keys(keys),.stat_elapsed(20'd0),
        .spec_ack(1'b0),.spec_data(8'd0));
    reg [84:0] expected[0:255];
    integer pushed=0,popped=0,i;
    always @(posedge clk) if(!rst) begin
        if(dut.event_push) begin
            expected[pushed]={dut.event_dropped,keys,dut.clock_ms,dut.event_seq+16'd1};
            pushed=pushed+1;
        end
        if(dut.event_pop) begin
            if(dut.event_fifo[dut.event_rd] !== expected[popped]) $fatal(1,"FIFO snapshot/order mismatch");
            popped=popped+1;
        end
        if(dut.event_count>16) $fatal(1,"FIFO count overflow");
    end
    initial begin
        repeat(5) @(negedge clk);rst=0;
        // Command parser itself is covered by tb_ble_link. Enable event mode
        // here to stress FIFO independently of UART RX timing.
        force dut.event_mode=1'b1;
        for(i=1;i<=40;i=i+1) begin
            @(negedge clk);keys=i;
            @(negedge clk);
        end
        repeat(60000) @(negedge clk);
        if(dut.event_dropped==0 || pushed+popped==0) $fatal(1,"overflow not exercised");
        if(pushed!=popped || dut.event_count!=0) $fatal(1,"FIFO did not drain");
        if(pushed+dut.event_dropped!=40) $fatal(1,"lost event accounting");
        // After overflow, a new transition carries the cumulative drop count.
        keys=0;repeat(4000) @(negedge clk);
        if(pushed!=popped) $fatal(1,"post-overflow release lost");
        $display("PASS tb_event_fifo: immutable snapshots, order, overflow accounting, recovery (%0d queued, %0d dropped)",pushed,dut.event_dropped);
        $finish;
    end
    initial begin #50000000;$fatal(1,"FIFO timeout");end
endmodule
