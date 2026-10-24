`timescale 1ns/1ps
module tb_touch_cdc;
    reg sclk=0,dclk=0,srst=1,drst=1,req=0,commit=0;
    reg [1007:0] data=0;
    wire [1007:0] front;
    always #9.5 sclk=~sclk;
    always #6.666 dclk=~dclk;
    touch_snapshot_cdc #(.WIDTH(1008)) dut(sclk,srst,data,dclk,drst,req,commit,front);
    reg [1007:0] captured;
    integer i;
    initial begin
        #100; srst=0; drst=0;
        for(i=1;i<=50;i=i+1) begin
            @(negedge sclk); data={1008{1'b1}}^i;
            @(negedge dclk); req=1;
            @(negedge dclk); req=0;
            wait(dut.pending==0 && dut.back_valid);
            captured=data; data=~data;
            repeat(9) @(negedge dclk);
            if(front===captured) $fatal(1,"front changed outside frame boundary");
            commit=1; @(negedge dclk); commit=0;
            if(front!==captured) $fatal(1,"torn or stale snapshot");
        end
        $display("PASS 50 asynchronous atomic frame snapshots"); $finish;
    end
    initial begin #100000; $fatal(1,"CDC timeout"); end
endmodule
