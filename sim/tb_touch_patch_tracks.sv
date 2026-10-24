`timescale 1ns/1ps
module tb_touch_patch_tracks;
    parameter CASES=1;
    parameter VECTOR_FILE="sim_out/touch-patches-v15/tracks-vectors.hex";
    parameter COORD_ONLY=0;
`ifdef GATE
    GSR GSR(.GSRI(1'b1));
`endif
    reg clk=0,rst=1,start=0;
    always #10 clk=~clk;
    reg [2591:0] vectors[0:CASES-1],v;
    wire busy,done,error;
    wire [209:0] points,owners;
    wire [159:0] strength;
    wire [20:0] notes,note_on,note_off;
    wire [19:0] cycles;
    integer c,wait_cycles,max_cycles=0;
    reg [209:0] compare_mask;
    integer b;
    touch_patch_tracks dut(.clk(clk),.rst(rst),.start(start),.count(v[867:864]),
        .delta(v[863:0]),.patches(v[1947:868]),.busy(busy),.done(done),.error(error),
        .points(points),.strength(strength),.owners(owners),.notes(notes),.note_on(note_on),.note_off(note_off),.cycles(cycles));
    initial begin
        $readmemh(VECTOR_FILE,vectors);
        compare_mask={210{1'b1}};
        if(COORD_ONLY)for(b=0;b<210;b=b+1)if(b%21==0 || b%21==10)compare_mask[b]=0;
        v=0;repeat(4)@(negedge clk);rst=0;
        for(c=0;c<CASES;c=c+1)begin
            v=vectors[c];
            if(v[2591])begin rst=1;repeat(3)@(negedge clk);rst=0;end
            start=1;@(negedge clk);start=0;wait_cycles=0;
            while(!done && wait_cycles<20000)begin @(negedge clk);wait_cycles=wait_cycles+1;end
            if(!done || error)$fatal(1,"timeout/error case=%0d state=%0d",c,dut.state);
            if((points&compare_mask)!==(v[2157:1948]&compare_mask) || (!COORD_ONLY &&
                (strength!==v[2317:2158] || owners!==v[2527:2318] ||
                notes!==v[2548:2528] || note_on!==v[2569:2549] || note_off!==v[2590:2570])))
                $fatal(1,"case=%0d points=%h/%h strength=%h/%h notes=%h/%h owners=%h/%h on=%h/%h off=%h/%h",c,
                points,v[2157:1948],strength,v[2317:2158],notes,v[2548:2528],owners,v[2527:2318],note_on,v[2569:2549],note_off,v[2590:2570]);
            if(cycles>max_cycles)max_cycles=cycles;
            if(c%120==119)begin $display("MATCH tracking case=%0d",c);$fflush();end
            @(negedge clk);
        end
        if(!COORD_ONLY)begin
        v=0;v[867:864]=11;start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
        if(!error || points!=0 || owners!=0 || notes!=0)$fatal(1,"invalid track count not rejected");
        @(negedge clk);v=0;start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
        if(error || points!=0 || owners!=0 || notes!=0)$fatal(1,"track error recovery failed");
        end
        if(COORD_ONLY)
            $display("PASS %0d actual full-build tracker cases: all 190 retained coordinate/valid bits match; unused outputs and cycle counter omitted",CASES);
        else
            $display("PASS %0d tracking/ownership cases: exact Q8 split, centroids, stable slots, strength, key owners and note transitions; maximum cycles=%0d; track capacity/recovery",CASES,max_cycles);
        $finish;
    end
endmodule
