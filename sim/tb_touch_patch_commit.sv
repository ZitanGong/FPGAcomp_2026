`timescale 1ns/1ps
module tb_touch_patch_commit;
    reg clk=0,rst=1,accept=0;
    always #10 clk=~clk;
    reg [1943:0] raw;
    reg [8:0] fresh=0;
    wire busy,done;
    integer i,j,timeout;
    touch_patch_input #(.CLK_HZ(525000),.COHERENT_RAW(1)) dut(
        .clk(clk),.rst(rst),.accept(accept),.raw(raw),.ready(9'h1ff),
        .fault(9'd0),.fresh(fresh),.oor(108'd0),.busy(busy),.done(done),
        .valid_frame(),.level(),.healthy(),.calibrated());
    task await_job;
        begin
            timeout=0;
            while(!done && timeout<1000)begin @(negedge clk);timeout=timeout+1;end
            if(!done)$fatal(1,"commit processing timeout");
            @(negedge clk);
        end
    endtask
    initial begin
        for(i=0;i<108;i=i+1)raw[i*18 +: 18]={10'd402,8'd100};
        repeat(4)@(negedge clk);rst=0;
        // A is pending while the downstream controller is occupied.
        fresh=1;@(negedge clk);fresh=0;repeat(2)@(negedge clk);
        // B is committed on the same edge as accepting pending A. The already
        // committed bank contains B; count that snapshot once, not A then B.
        raw[17:0]={10'd404,8'd100};fresh=1;accept=1;
        @(negedge clk);fresh=0;
        if(dut.job[17:0]!=={10'd404,8'd100})$fatal(1,"accepted stale commit bank");
        await_job;
        if(dut.warm[0]!=1)$fatal(1,"merged commits counted incorrectly");
        repeat(600)@(negedge clk);
        if(dut.warm[0]!=1)$fatal(1,"same simultaneous commit counted twice");
        for(j=1;j<9;j=j+1)if(dut.warm[j]!=0)$fatal(1,"uncommitted chip learned");
        raw[17:0]={10'd406,8'd100};fresh=1;@(negedge clk);fresh=0;
        await_job;
        if(dut.warm[0]!=2)$fatal(1,"next distinct commit was lost");
        repeat(400)@(negedge clk);
        if(dut.warm[0]!=2)$fatal(1,"held raw bank was learned again");
        $display("PASS commit: simultaneous accept/fresh consumes newest coherent bank once; held bank is not recounted; next commit preserved");
        $finish;
    end
endmodule
