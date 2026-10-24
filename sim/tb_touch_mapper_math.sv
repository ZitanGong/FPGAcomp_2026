`timescale 1ns/1ps
module tb_touch_mapper_math;
    reg [20:0] geometry[0:107];
    integer w,x,ch;
    touch_piano dut(.clk(1'b0),.rst(1'b1),.enable(1'b0),
        .delta(864'd0),.oor(108'd0),.ready(9'd0),.fault(9'd0),.fresh(9'd0));
    initial begin
        $readmemh("rom/touch_xy.hex",geometry);
        for(ch=0;ch<108;ch=ch+1)
            if(dut.geometry(ch)!==geometry[ch])$fatal(1,"geometry mismatch channel %0d",ch);
        for(w=0;w<256;w=w+1)
            for(x=0;x<1024;x=x+1)
                if(dut.mul810(w,x)!==w*x)$fatal(1,"product mismatch w=%0d x=%0d",w,x);
        $display("PASS 108 geometry entries and all 262144 unsigned products are exact");
        $finish;
    end
endmodule
