`timescale 1ns/1ps
module tb_touch_mapping_diagnosis;
    `include "mapping_count.vh"
    reg clk=0,rst=1,enable=1;
    always #5 clk=~clk;
    reg [863:0] delta=0;
    wire [20:0] gate;
    wire [83:0] points;
    wire update;
    wire [83:0] unfiltered;
    reg [863:0] vectors[0:CASES-1];
    reg [20:0] expected[0:CASES-1];
    touch_piano #(.CLK_HZ(2000000)) dut(.clk(clk),.rst(rst),.enable(enable),
        .delta(delta),.oor(108'd0),.ready(9'h1ff),.fault(9'd0),.fresh(9'h1ff),
        .gate(gate),.points(points),.update(update));
    touch_piano #(.CLK_HZ(2000000),.XY_SHIFT(0)) raw_dut(.clk(clk),.rst(rst),.enable(enable),
        .delta(delta),.oor(108'd0),.ready(9'h1ff),.fault(9'd0),.fresh(9'h1ff),
        .points(unfiltered));
    integer c,k,f,n,checks=0;
    task frame;
        begin @(posedge update);@(negedge clk);end
    endtask
    task record(input integer case_id,input integer frame_id);
        begin
            n=0;for(k=0;k<4;k=k+1) n=n+gate[k];
            $fwrite(f,"%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d\n",case_id,frame_id,n,
                points[19:10],points[9:0],points[40:31],points[30:21],
                points[61:52],points[51:42],points[82:73],points[72:63],unfiltered[19:10],unfiltered[9:0]);
        end
    endtask
    initial begin
        $readmemh("sim_out/touch_integration_v11/mapping_vectors.hex",vectors);
        $readmemh("sim_out/touch_integration_v11/mapping_expected.hex",expected);
        f=$fopen("docs/validation/touch-integration-v11/mapping_rtl.csv","w");
        $fwrite(f,"case,frame,count,x0,y0,x1,y1,x2,y2,x3,y3,unfiltered_x0,unfiltered_y0\n");
        for(c=0;c<CASES;c=c+1) begin
            rst=1;repeat(3) @(negedge clk);delta=vectors[c];rst=0;
            frame;record(c,0);
            if(expected[c][20]) begin
                if(gate!==1 || points[19:0]!==expected[c][19:0])
                    $fatal(1,"centroid arithmetic failed case %0d expected %h got %h gate %h",c,expected[c],points[20:0],gate);
                checks=checks+1;
            end else begin
                repeat(15) frame;record(c,15);
            end
        end
        // Exactly the same final data as middle-peak case, approached from left.
        rst=1;repeat(3) @(negedge clk);delta=vectors[CASES-3];rst=0;
        repeat(8) frame;
        delta=vectors[CASES-2];repeat(16) frame;record(CASES,16);
        // Weak lock holds a shifted, otherwise correctly computed centroid.
        rst=1;repeat(3) @(negedge clk);delta=vectors[CASES-5];rst=0;
        repeat(8) frame;
        delta=vectors[CASES-4];repeat(30) frame;record(CASES+1,30);
        if(dut.tx[0]!=expected[CASES-4][19:10] || points[19:10]!=expected[CASES-5][19:10]
            || unfiltered[19:0]!=expected[CASES-4][19:0])
            $fatal(1,"weak-lock reproduction changed: re-evaluate the diagnosis");
        $fclose(f);
        $display("PASS mapping diagnosis: %0d single/adjacent-pair exact-centroid checks; broad activation and history recorded separately",checks);
        $finish;
    end
    initial begin #100000000;$fatal(1,"mapping diagnosis timeout");end
endmodule
