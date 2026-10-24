`timescale 1ns/1ps
module tb_piano_polyphony;
    GSR GSR(.GSRI(1'b1));
    reg clk=0,rst=1,ce=0;
    always #10 clk=~clk;
    reg [20:0] keys=21'h002910;
    wire signed [15:0] pcm;
    wire valid,clip;
    synth21 #(.GAIN(3),.SHIFT(6)) dut(clk,rst,ce,keys,2'd3,3'd5,16'sd0,
        1'b0,5'd0,32'd0,16'd0,16'd0,16'hffff,16'd0,pcm,valid,clip);
    integer n,sounding=0;
    genvar g;
    generate for(g=0;g<21;g=g+1) begin: CHECK
        always @(negedge ce) begin
            repeat(200) @(negedge clk);
            if(dut.V[g].u_voice.u_piano.busy) $fatal(1,"voice %0d missed deadline",g);
        end
    end endgenerate
    task sample;
        begin
            @(negedge clk); ce=1;
            @(negedge clk); ce=0;
            @(posedge valid); #1;
            if((^pcm)===1'bx) $fatal(1,"unknown polyphonic output");
            if(clip) $fatal(1,"unexpected clipping at default volume 5");
            if(pcm!=0) sounding=sounding+1;
            repeat(230) @(negedge clk);
        end
    endtask
    initial begin
        repeat(4) @(negedge clk); rst=0;
        repeat(1024) sample();
        if(sounding<200) $fatal(1,"four-note chord silent");
        if(dut.V[4].u_voice.u_piano.phases[0]==dut.V[11].u_voice.u_piano.phases[0])
            $fatal(1,"voices lost independent phases");
        // Cover the longest fitted 80 ms attack and its subsequent peak.
        keys=21'h1fffff; repeat(8192) sample();
        keys=0; repeat(64) sample();
        $display("PASS tb_piano_polyphony: four and 21 voices, independent phase, deadline, no clip at default volume 5");
        $finish;
    end
endmodule
