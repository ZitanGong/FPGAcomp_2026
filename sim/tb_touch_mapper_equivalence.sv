`timescale 1ns/1ps
// Actual vendor-primitive synthesized module versus the pre-fix behavioral RTL.
// This checks the implementation of the existing algorithm, not finger accuracy.
module tb_touch_mapper_equivalence;
    parameter CASES=90;
    reg clk=0,rst=1;
    always #10 clk=~clk;
    GSR GSR(.GSRI(1'b1));
    reg [863:0] delta=0,vectors[0:CASES-1];
    wire [83:0] gp,rp,gr,rr;
    wire [20:0] gn,rn;
    wire gu,ru;
    reg gd=0,rd=0;
    integer c,cycles,passes=0;
    touch_probe_top gate(.clk(clk),.rst(rst),.delta(delta),.fresh(9'h1ff),
        .points(gp),.raw_points(gr),.update(gu),.notes(gn));
    touch_piano_ref reference(.clk(clk),.rst(rst),.enable(1'b1),
        .delta(delta),.oor(108'd0),.ready(9'h1ff),.fault(9'd0),.fresh(9'h1ff),
        .points(rp),.debug_raw_points(rr),.update(ru),.note_mask(rn));
    always @(posedge clk) if(!rst) begin
        if(gu)gd<=1;
        if(ru)rd<=1;
    end
    task step;
        begin
            gd=0;rd=0;
            force gate.dut.tick=32'd52499;force reference.tick=32'd52499;
            repeat(2)@(negedge clk);release gate.dut.tick;release reference.tick;
            cycles=0;
            while(!(gd&&rd) && cycles<16000) begin @(negedge clk);cycles=cycles+1;end
            if(!(gd&&rd))$fatal(1,"timeout case=%0d gate=%b ref=%b",c,gd,rd);
            if(gp!==rp || gr!==rr || gn!==rn)
                $fatal(1,"case=%0d points %h/%h raw %h/%h notes %h/%h",c,gp,rp,gr,rr,gn,rn);
            passes=passes+1;
        end
    endtask
    initial begin
        $readmemh("sim_out/touch_dataset_20261019/equivalence_vectors.hex",vectors);
        for(c=0;c<CASES;c=c+1) begin
            $display("START case=%0d simulation_time=%0t",c,$time);$fflush();
            rst=1;repeat(5)@(negedge clk);delta=vectors[c];rst=0;
            repeat(5)@(negedge clk);step;
            // Retain tracking/filter state across a repeated scan, a coordinate
            // perturbation and a release. Do not only check the first output.
            delta=delta>>8;step;step;
            delta=0;step;
            $display("MATCH case=%0d updates=%0d simulation_time=%0t",c,passes,$time);$fflush();
        end
        $display("PASS %0d synthesized/RTL updates: points, raw points and note masks bit-exact",passes);
        $finish;
    end
endmodule
