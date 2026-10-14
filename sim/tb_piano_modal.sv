`timescale 1ns/1ps
module tb_piano_modal;
    reg clk=0,rst=1,ce=0,enable=1,gate=0;
    always #10 clk=~clk;
    wire signed [15:0] pcm;
    wire busy;
    piano_modal dut(clk,rst,ce,enable,gate,32'd21949333,pcm,busy);
    integer n,k,nonzero=0,fd;
    task sample;
        begin
            @(negedge clk); ce=1;
            @(negedge clk); ce=0;
            for(k=0;k<200;k=k+1) @(negedge clk);
            if(busy) $fatal(1,"modal deadline exceeded");
            if((^pcm)===1'bx) $fatal(1,"unknown PCM");
            if(pcm!=0) nonzero=nonzero+1;
            if(fd) $fdisplay(fd,"%0d",pcm);
            // Accelerated test: decay is counted in ce events, not wall time.
            // A 200-clock deadline is stricter than the real 1024-clock budget.
            repeat(20) @(negedge clk);
        end
    endtask
    initial begin
        repeat(4) @(negedge clk); rst=0;
        fd=$fopen("sim_out/piano_modal_pcm.txt","w");
        gate=1; repeat(512) sample();
        if(nonzero<400) $fatal(1,"piano did not sound");
        gate=0; repeat(31300) sample();
        $fclose(fd); fd=0;
        if(pcm!=0) $fatal(1,"release residue");
        gate=1; repeat(64) sample();
        if(pcm==0) $fatal(1,"retrigger failed");
        enable=0; sample();
        if(pcm!=0) $fatal(1,"disabled output not silent");
        $display("PASS tb_piano_modal: frame deadline, trigger, release, retrigger, disable");
        $finish;
    end
endmodule
