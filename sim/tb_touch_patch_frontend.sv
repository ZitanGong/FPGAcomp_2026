`timescale 1ns/1ps
module tb_touch_patch_frontend;
    parameter CASES=1;
    parameter VECTOR_FILE="sim_out/touch-patches-v15/frontend-vectors.hex";
`ifdef GATE
    GSR GSR(.GSRI(1'b1));
`endif
    reg clk=0,rst=1;
    always #10 clk=~clk;
    reg [2547:0] vectors[0:CASES-1],v;
    reg [1943:0] calibration[0:63],raw=0;
    reg [647:0] offsets[0:0];
    reg [8:0] fresh=0,ready=511,fault=0;
    wire [8:0] calibrated;
    wire [2:0] error;
    wire [209:0] points,owners;
    wire [159:0] strength;
    wire [20:0] notes;
    wire done;
    integer c,i,wait_cycles;
    touch_patch_frontend
`ifndef GATE
    #(.CLK_HZ(5250000))
`endif
    dut(.clk(clk),.rst(rst),.raw(raw),
        .ready(ready),.fault(fault),.fresh(fresh),.oor(108'd0),.calibrated(calibrated),
        .error(error),.points(points),.strength(strength),.owners(owners),.notes(notes),.done(done));
    task send;
        begin fresh=511;@(negedge clk);fresh=0;end
    endtask
    task await_frame;
        begin
            wait_cycles=0;
            while(!done && wait_cycles<250010)begin @(negedge clk);wait_cycles=wait_cycles+1;end
            if(!done || error)$fatal(1,"frontend timeout/error case=%0d error=%0d calib=%h",c,error,calibrated);
        end
    endtask
    initial begin
        $readmemh("sim_out/touch-patches-v15/calibration-vectors.hex",calibration);
        $readmemh("sim_out/touch-patches-v15/calibration-offset.hex",offsets);
        $readmemh(VECTOR_FILE,vectors);
        v=0;repeat(4)@(negedge clk);rst=0;
        for(c=0;c<64;c=c+1)begin
            raw=calibration[c];send;
`ifdef GATE
            repeat(335)@(negedge clk);
`else
            wait(dut.input_stage.busy);wait(dut.input_stage.done);@(negedge clk);
`endif
            // Holding the previous snapshot must not count as another sample.
            repeat(2)@(negedge clk);
        end
        if(calibrated!=511)$fatal(1,"calibration did not complete %h",calibrated);
`ifndef GATE
        for(i=0;i<108;i=i+1)
            if(dut.input_stage.offset[i]!==offsets[0][i*6 +: 6])$fatal(1,"offset mismatch ch=%0d actual=%0d expected=%0d",i,$signed(dut.input_stage.offset[i]),$signed(offsets[0][i*6 +: 6]));
`endif
        for(c=0;c<CASES;c=c+1)begin
            v=vectors[c];raw=v[1943:0];send;await_frame;
            if(points!==v[2153:1944] || strength!==v[2313:2154] || owners!==v[2523:2314] || notes!==v[2544:2524])begin
`ifndef GATE
                for(i=0;i<108;i=i+1)if(dut.job_level[i*8 +: 8]>=7)
                    $display("DEBUG ch=%0d level=%0d offset=%0d raw=%h jobraw=%h",i,dut.job_level[i*8 +: 8],$signed(dut.input_stage.offset[i]),raw[i*18 +: 18],dut.input_stage.job[i*18 +: 18]);
`endif
                $fatal(1,"case=%0d points=%h/%h strength=%h/%h owners=%h/%h notes=%h/%h",c,points,v[2153:1944],strength,v[2313:2154],owners,v[2523:2314],notes,v[2544:2524]);
            end
            if(c%240==239)begin $display("MATCH raw frontend frame=%0d",c);$fflush();end
            @(negedge clk);
        end
`ifndef GATE
        // No new chip commits: expiry must schedule a release by itself.
        repeat(110000)@(negedge clk);
        if(points!=0 || notes!=0)$fatal(1,"stale data remained active");
`endif
`ifdef GATE
        $display("PASS %0d synthesized raw frontend frames: real idle calibration, exact points/strength/owners/notes; expiry separately checked in RTL",CASES);
`else
        $display("PASS %0d raw frontend frames: distinct-commit calibration, exact normalized signals/points/strength/owners, stale release",CASES);
`endif
        $finish;
    end
endmodule
