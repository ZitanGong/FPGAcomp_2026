`timescale 1ns/1ps
module tb_touch_patch_input;
    parameter COHERENT_RAW=0;
    reg clk=0,rst=1;
    always #10 clk=~clk;
    reg [1943:0] raw=0;
    reg [8:0] ready=511,fault=0,fresh=0;
    wire busy,done,valid_frame;
    wire [863:0] level;
    wire [107:0] healthy;
    wire [8:0] calibrated;
    integer i,j;
    touch_patch_input #(.CLK_HZ(525000),.COHERENT_RAW(COHERENT_RAW)) dut(.clk(clk),.rst(rst),.accept(1'b1),
        .raw(raw),.ready(ready),.fault(fault),.fresh(fresh),.oor(108'd0),.busy(busy),
        .done(done),.valid_frame(valid_frame),.level(level),.healthy(healthy),.calibrated(calibrated));
    task send;
        begin
            fresh=511;@(negedge clk);fresh=0;
            wait(busy);wait(done);@(negedge clk);repeat(3)@(negedge clk);
        end
    endtask
    initial begin
        for(i=0;i<108;i=i+1)raw[i*18 +: 18]={10'd402,8'd100};
        raw[17:0]={10'd380,8'd100}; // one touched electrode on chip zero
        repeat(4)@(negedge clk);rst=0;
        for(j=0;j<10;j=j+1)send;
        if(dut.warm[0]!=0 || dut.warm[1]!=10 || calibrated!=0)$fatal(1,"touch was learned as idle");
        repeat(500)@(negedge clk);
        if(dut.warm[1]!=10)$fatal(1,"duplicate snapshot counted as new calibration sample");
        raw[17:0]={10'd402,8'd100};
        for(j=0;j<64;j=j+1)send;
        if(calibrated!=511)$fatal(1,"calibration not complete");
        for(i=0;i<108;i=i+1)if($signed(dut.offset[i])!=-2)$fatal(1,"signed calibration offset mismatch %0d",i);
        send;
        if(!valid_frame || level!=0)$fatal(1,"normalized idle nonzero");
        raw[17:0]={10'd380,8'd100};send;
        if(level[7:0]!=22)$fatal(1,"normalized touch wrong");
        ready=0;fault=511;
        wait(busy);wait(done);@(negedge clk);
        if(healthy!=0 || level!=0)$fatal(1,"health failure did not release levels");
        ready=511;fault=0;send;
        if(level[7:0]!=22)$fatal(1,"health recovery failed");
        repeat(11000)@(negedge clk);
        if(healthy!=0 || level!=0)$fatal(1,"stale data did not expire without fresh input");
        // RAM is not reset: a later calibration must start each sum from zero
        // and replace the previous negative offset with the new positive one.
        rst=1;repeat(4)@(negedge clk);rst=0;
        for(i=0;i<108;i=i+1)raw[i*18 +: 18]={10'd397,8'd100};
        for(j=0;j<64;j=j+1)send;
        if(calibrated!=511)$fatal(1,"recalibration not complete");
        for(i=0;i<108;i=i+1)if($signed(dut.offset[i])!=3)$fatal(1,"RAM retained old calibration %0d",i);
        send;
        if(!valid_frame || level!=0)$fatal(1,"recalibrated idle nonzero");
        $display("PASS input: touch pauses calibration, distinct commits, signed idle offset, normalization, health release/recovery, stale expiry and reset/recalibration of unreset RAM");
        $finish;
    end
endmodule
