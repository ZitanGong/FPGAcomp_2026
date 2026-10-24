`timescale 1ns/1ps
module tb_touch_neighbours;
    `include "neighbour_count.vh"
    reg clk=0,rst=1;
    always #5 clk=~clk;
    reg [863:0] delta=0;
    wire [20:0] gate,notes;
    wire [83:0] points,raw_points,unfiltered;
    wire update;
    reg [863:0] vectors[0:CASES-1],profiles[0:7];
    reg [83:0] expected[0:CASES-1];
    touch_piano #(.CLK_HZ(2000000)) dut(.clk(clk),.rst(rst),.enable(1'b1),
        .delta(delta),.oor(108'd0),.ready(9'h1ff),.fault(9'd0),.fresh(9'h1ff),
        .gate(gate),.note_mask(notes),.points(points),.update(update));
    touch_piano #(.CLK_HZ(2000000),.XY_SHIFT(0)) raw_dut(.clk(clk),.rst(rst),.enable(1'b1),
        .delta(delta),.oor(108'd0),.ready(9'h1ff),.fault(9'd0),.fresh(9'h1ff),.points(unfiltered));
    assign raw_points=dut.raw_points;
    integer cycles=0,start_cycle=0,max_compute=0,c,n,k,f,stage,frame_no=0;
    always @(posedge clk) begin
        cycles=cycles+1;
        if(!rst && dut.state==0 && dut.ms_tick) start_cycle=cycles;
    end
    task frame;
        begin
            @(posedge update);@(negedge clk);
            if(cycles-start_cycle>max_compute) max_compute=cycles-start_cycle;
        end
    endtask
    task reset_data(input [863:0] value);
        begin rst=1;repeat(3) @(negedge clk);delta=value;rst=0;end
    endtask
    task record(input integer s);
        begin
            n=0;for(k=0;k<4;k=k+1) n=n+gate[k];
            $fwrite(f,"%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d\n",
                s,frame_no,n,gate,notes,
                points[19:10],points[9:0],points[40:31],points[30:21],points[61:52],points[51:42],points[82:73],points[72:63],
                raw_points[19:10],raw_points[9:0],raw_points[40:31],raw_points[30:21],
                raw_points[61:52],raw_points[51:42],raw_points[82:73],raw_points[72:63],cycles-start_cycle);
            frame_no=frame_no+1;
        end
    endtask
    task trace(input integer p,input integer frames);
        begin delta=profiles[p];repeat(frames) begin frame;record(p);end end
    endtask
    initial begin
        $readmemh("sim_out/touch_integration_v12/neighbour_vectors.hex",vectors);
        $readmemh("sim_out/touch_integration_v12/neighbour_expected.hex",expected);
        $readmemh("sim_out/touch_integration_v12/neighbour_profiles.hex",profiles);
        f=$fopen("docs/validation/touch-integration-v12/neighbour_rtl.csv","w");
        $fwrite(f,"profile,frame,count,gate,notes,x0,y0,x1,y1,x2,y2,x3,y3,raw_x0,raw_y0,raw_x1,raw_y1,raw_x2,raw_y2,raw_x3,raw_y3,compute_cycles\n");
        for(c=0;c<CASES;c=c+1) begin
            reset_data(vectors[c]);frame;
            if(points!==expected[c]) $fatal(1,"component/centroid mismatch case %0d expected=%h got=%h",c,expected[c],points);
        end
        // Clear -> weak bridge -> clear: count changes without moving either peak.
        reset_data(profiles[0]);trace(0,8);trace(1,8);
        n=0;for(k=0;k<4;k=k+1) n=n+gate[k];
        if(n!=1) $fatal(1,"weak bridge reproduction changed");
        trace(2,8);
        n=0;for(k=0;k<4;k=k+1) n=n+gate[k];
        if(n!=2) $fatal(1,"separated peaks did not recover");
        for(c=0;c<6;c=c+1) begin trace(1,1);trace(2,1);end
        // Peak order exchange must preserve two already separated IDs.
        reset_data(profiles[3]);trace(3,5);trace(4,5);
        if(raw_points[19:0]!={10'd56,10'd346} || raw_points[40:21]!={10'd227,10'd288})
            $fatal(1,"one-to-one ID tracking failed on separated peaks");
        // Four-slot candidate cap applied before tracking: weak real contact
        // competes with three independent false regions in this synthetic case.
        reset_data(profiles[5]);trace(5,5);trace(6,5);trace(7,5);
        for(c=0;c<4;c=c+1) begin trace(6,1);trace(7,1);end
        $fclose(f);
        if(max_compute>=52500) $fatal(1,"mapper compute exceeds 1 ms at production clock");
        $display("PASS touch neighbours: %0d actual-geometry component/centroid checks; 4/5 bridge flicker, merge/split IDs, peak exchange, four-slot truncation recorded; max compute=%0d clocks",CASES,max_compute);
        $finish;
    end
    initial begin #100000000;$fatal(1,"neighbour diagnosis timeout");end
endmodule
