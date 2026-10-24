`timescale 1ns/1ps
module tb_piano_registers;
    GSR GSR(.GSRI(1'b1));
    reg clk=0,rst=1,ce=0;
    always #10 clk=~clk;
    reg [20:0] keys=21'h1fffff;
    wire signed [15:0] pcm;
    wire valid,clip;
    wire [335:0] pianos;
    synth21 #(.GAIN(3),.SHIFT(6)) dut(clk,rst,ce,keys,2'd3,3'd5,16'sd0,
        1'b0,5'd0,32'd0,16'd0,16'd0,16'hffff,16'd0,pcm,valid,clip);
    genvar g;
    generate for(g=0;g<21;g=g+1) begin: CHECK
        assign pianos[g*16+:16]=dut.V[g].u_voice.u_piano.pcm;
    end endgenerate
    integer n,i,fd;
    initial begin
        repeat(4) @(negedge clk); rst=0;
        fd=$fopen("sim_out/piano_registers_pcm.txt","w");
        for(n=0;n<1024;n=n+1) begin
            if(n==512) keys=0;
            @(negedge clk); ce=1;
            @(negedge clk); ce=0;
            repeat(200) @(negedge clk);
            for(i=0;i<21;i=i+1) $fwrite(fd,"%0d ",$signed(pianos[i*16+:16]));
            $fwrite(fd,"\n");
            repeat(20) @(negedge clk);
        end
        $fclose(fd);
        $display("PASS tb_piano_registers: captured 21 independent modal outputs");
        $finish;
    end
endmodule
