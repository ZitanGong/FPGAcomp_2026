`timescale 1ns/1ps
module tb_piano_hybrid;
    reg clk=0,rst=1,ce=0,enable=1,gate=1;
    always #10 clk=~clk;
    wire signed [15:0] pcm,no_noise,held;
    wire b0,b1,b2;
    piano_modal dut(clk,rst,ce,enable,gate,32'd21949333,pcm,b0);
    piano_modal #(.TRANSIENT_ENABLE(0)) clean(clk,rst,ce,enable,gate,32'd21949333,no_noise,b1);
    piano_modal control(clk,rst,ce,enable,1'b1,32'd21949333,held,b2);
    integer k,n,differences=0;
    reg [63:0] lhs,rhs;
    task sample;
        begin
            @(negedge clk); ce=1;
            @(negedge clk); ce=0;
            repeat(200) @(negedge clk);
            if(b0 || b1 || b2) $fatal(1,"shared multiplier deadline");
            if((^pcm)===1'bx) $fatal(1,"unknown hybrid sample");
            if(pcm!=no_noise) differences=differences+1;
            repeat(20) @(negedge clk);
        end
    endtask
    initial begin
        repeat(4) @(negedge clk); rst=0;
        repeat(1024) sample();
        if(differences<100) $fatal(1,"transient not contributing");
        if(clean.noise_env!=0) $fatal(1,"transient disable ignored");
        gate=0; repeat(1024) sample();
        // Compare release to a held control, eliminating natural decay differences.
        lhs={40'd0,dut.slow[15]}*{40'd0,control.slow[0]};
        rhs={40'd0,dut.slow[0]}*{40'd0,control.slow[15]};
        $display("damping: released %0d %0d held %0d %0d, lhs %0d rhs %0d",dut.slow[0],dut.slow[15],control.slow[0],control.slow[15],lhs,rhs);
        if(lhs>=rhs) $fatal(1,"independent mode damping not applied");
        enable=0; sample();
        if(pcm!=0 || dut.noise_env!=0) $fatal(1,"hybrid disable residue");
        enable=1; gate=1; repeat(32) sample();
        if(pcm==0) $fatal(1,"hybrid retrigger");
        $display("PASS tb_piano_hybrid: transient A/B, mode-specific note-off damping, deadline, disable/retrigger");
        $finish;
    end
endmodule
