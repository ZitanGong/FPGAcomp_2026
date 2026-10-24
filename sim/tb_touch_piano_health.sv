`timescale 1ns/1ps
module tb_touch_piano_health;
    reg clk=0,rst=1,enable=1;
    always #5 clk=~clk;
    reg [863:0] delta=0;
    reg [107:0] oor=0;
    reg [8:0] ready=9'h1ff,fault=0,fresh=9'h1ff;
    wire [20:0] gate;
    wire [83:0] points;
    wire update;
    touch_piano #(.CLK_HZ(2000000)) dut(.clk(clk),.rst(rst),.enable(enable),
        .delta(delta),.oor(oor),.ready(ready),.fault(fault),.fresh(fresh),
        .gate(gate),.points(points),.update(update));
    task frame;begin @(posedge update);@(negedge clk);end endtask
    task expect_gate(input bit active);
        begin frame;frame;if((|gate)!==active) $fatal(1,"health mask gate mismatch");end
    endtask
    initial begin
        repeat(3) @(negedge clk);rst=0;delta[5*8 +: 8]=60;expect_gate(1);
        oor[5]=1;expect_gate(0);oor[5]=0;expect_gate(1);
        fault[0]=1;expect_gate(0);fault[0]=0;expect_gate(1);
        ready[0]=0;expect_gate(0);ready[0]=1;expect_gate(1);
        fresh=0;repeat(22) frame;
        if(gate!=0) $fatal(1,"stale sensor held an active note");
        fresh=9'h1ff;expect_gate(1);
        enable=0;@(negedge clk);@(negedge clk);
        if(gate!=0 || points!=0) $fatal(1,"disabled mapper held output");
        $display("PASS touch health: OOR, fault, not-ready, stale timeout, fresh recovery, disable all release gates");$finish;
    end
endmodule
