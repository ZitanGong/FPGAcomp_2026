`timescale 1ns/1ps
module tb_touch_patch_cover;
    parameter CASES=1;
    reg clk=0,rst=1,start=0;
    always #10 clk=~clk;
    reg [1111:0] vectors[0:CASES-1],v;
    wire busy,done,overflow;
    wire [3:0] count;
    wire [119:0] patches;
    wire [11:0] cost;
    wire [19:0] cycles;
    integer c,k,wait_cycles,max_cycles=0;
    touch_patch_cover dut(.clk(clk),.rst(rst),.start(start),.cell_count(v[3:0]),
        .energy(v[195:4]),.option_masks(v[915:196]),.option_valid(v[975:916]),
        .busy(busy),.done(done),.overflow(overflow),.count(count),.patches(patches),.cost(cost),.cycles(cycles));
    initial begin
        $readmemh("sim_out/touch-patches-v15/core-vectors.hex",vectors);
        v=0;repeat(4)@(negedge clk);rst=0;
        for(c=0;c<CASES;c=c+1)begin
            v=vectors[c];start=1;@(negedge clk);start=0;wait_cycles=0;
            while(!done && wait_cycles<100000)begin @(negedge clk);wait_cycles=wait_cycles+1;end
            if(!done || overflow)$fatal(1,"timeout/overflow case=%0d n=%0d state=%0d",c,v[3:0],dut.state);
            if(cost!==v[987:976] || count!==v[991:988] || patches!==v[1111:992])
                $fatal(1,"case=%0d n=%0d cost=%0d/%0d count=%0d/%0d patches=%h/%h",c,v[3:0],cost,v[987:976],count,v[991:988],patches,v[1111:992]);
            if(cycles>max_cycles)max_cycles=cycles;
            @(negedge clk);
        end
        // Invalid component size must report overflow, not a truncated answer.
        v=13;start=1;@(negedge clk);start=0;wait(!busy);@(negedge clk);
        if(!overflow || count!=0 || patches!=0)$fatal(1,"invalid component did not reject cleanly");
        $display("PASS %0d local component cases: exact cost/count/support masks; maximum cycles=%0d; invalid size rejected",CASES,max_cycles);
        $finish;
    end
endmodule
