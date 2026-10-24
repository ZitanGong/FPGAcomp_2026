`timescale 1ns/1ps
// New commits must update the pending bank, never the active calculation bank.
module tb_touch_patch_snapshot;
    reg clk=0,rst=1;
    always #10 clk=~clk;
    reg [1943:0] raw;
    reg [8:0] fresh=0;
    wire [8:0] calibrated;
    wire [2:0] error;
    wire [209:0] points,owners;
    wire [159:0] strength;
    wire [20:0] notes;
    wire done;
    integer i,j,n,waits;
    reg [863:0] frozen_level;
    `include "src/touch/touch_patch_tables.vh"
    touch_patch_frontend #(.CLK_HZ(5250000)) dut(.clk(clk),.rst(rst),.raw(raw),
        .ready(9'h1ff),.fault(9'd0),.fresh(fresh),.oor(108'd0),
        .calibrated(calibrated),.error(error),.points(points),.strength(strength),
        .owners(owners),.notes(notes),.done(done));
    task idle_raw;
        begin for(j=0;j<108;j=j+1)raw[j*18 +: 18]={10'd512,8'd128};end
    endtask
    task commit;
        begin fresh=511;@(negedge clk);fresh=0;end
    endtask
    task verify_point;
        input integer channel;
        reg [20:0] xy;
        begin
            xy=patch_xy(channel);n=0;
            for(j=0;j<10;j=j+1)if(points[j*21+20])begin
                n=n+1;
                if(points[j*21 +: 21]!==xy || strength[j*16 +: 16]!==16'd60)
                    $fatal(1,"mixed transaction point=%h expected=%h strength=%0d",points[j*21 +: 21],xy,strength[j*16 +: 16]);
            end
            if(n!=1 || error)$fatal(1,"snapshot output invalid count=%0d error=%0d",n,error);
        end
    endtask
    initial begin
        idle_raw;repeat(4)@(negedge clk);rst=0;
        for(i=0;i<64;i=i+1)begin
            commit;wait(dut.input_stage.busy);wait(dut.input_stage.done);@(negedge clk);
        end
        if(calibrated!=511)$fatal(1,"snapshot calibration failed");
        idle_raw;raw[0 +: 18]={10'd452,8'd128};commit;
        wait(dut.state==1);@(negedge clk);frozen_level=dut.job_level;
        idle_raw;raw[10*18 +: 18]={10'd452,8'd128};commit;
        idle_raw;raw[20*18 +: 18]={10'd452,8'd128};commit;
        waits=0;
        while(!done && waits<250010)begin
            if(dut.job_level!==frozen_level)$fatal(1,"active bank changed during detector/tracker work");
            @(negedge clk);waits=waits+1;
        end
        if(!done)$fatal(1,"first transaction timeout");
        verify_point(0);@(negedge clk);
        waits=0;
        while(!done && waits<250010)begin @(negedge clk);waits=waits+1;end
        if(!done)$fatal(1,"pending transaction was lost");
        verify_point(20);
        $display("PASS snapshot: active level bank immutable; commits during work coalesce to latest pending frame, both complete outputs exact");
        $finish;
    end
endmodule
