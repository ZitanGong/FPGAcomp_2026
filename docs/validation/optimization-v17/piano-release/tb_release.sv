// Compares the shared piano_bank against three independent piano_modal engines
// (one per key) sample by sample. Same stimulus, same parameters, same seeds:
// any difference means the sharing/context-swap layer changed the sound.
`timescale 1ns/1ps
module tb_piano_bank;
    GSR GSR(.GSRI(1'b1));
    reg clk=0,rst=1,ce=0,gate=0;
    always #10 clk=~clk;

    localparam [31:0] FCW = 32'd21949333;

    wire signed [15:0] ref0,ref1,ref2;
    wire b0,b1,b2;
    piano_modal #(.MODE_FILE("rom/piano_00.hex"),.SINE_FILE("rom/piano_sine.hex"),
                  .NOISE_SEED(16'hace1 ^ 16'd293)) u_ref0(
        .clk(clk),.rst(rst),.ce(ce),.enable(1'b1),.gate(gate),.fcw(FCW),
        .pcm(ref0),.busy(b0));
    piano_modal #(.MODE_FILE("rom/piano_01.hex"),.SINE_FILE("rom/piano_sine.hex"),
                  .NOISE_SEED(16'hace1 ^ 16'd261)) u_ref1(
        .clk(clk),.rst(rst),.ce(ce),.enable(1'b1),.gate(gate),.fcw(FCW),
        .pcm(ref1),.busy(b1));
    piano_modal #(.MODE_FILE("rom/piano_02.hex"),.SINE_FILE("rom/piano_sine.hex"),
                  .NOISE_SEED(16'hace1 ^ 16'd232)) u_ref2(
        .clk(clk),.rst(rst),.ce(ce),.enable(1'b1),.gate(gate),.fcw(FCW),
        .pcm(ref2),.busy(b2));

    reg [2:0] b_gate=0,b_enable=0;
    wire [3*16-1:0] b_pcm;
    piano_bank #(.NVOX(3),.VPV(3)) u_bank(
        .clk(clk),.rst(rst),.ce(ce),
        .v_gate(b_gate),.v_enable(b_enable),
        .v_fcw({3{FCW}}),.v_pcm(b_pcm));

    integer n=0,bad=0,nonzero=0;
    reg [15:0] q0,q1,q2;

    task frame;
        begin
            @(negedge clk); ce=1;
            @(negedge clk); ce=0;
            repeat(1010) @(negedge clk);      // rest of the 1024-clock audio frame
            q0=b_pcm[15:0]; q1=b_pcm[31:16]; q2=b_pcm[47:32];
            if(q0!==ref0 || q1!==ref1 || q2!==ref2) begin
                bad=bad+1;
                if(bad<6) $display("MISMATCH frame=%0d ref=(%h %h %h) bank=(%h %h %h)",
                                   n,ref0,ref1,ref2,q0,q1,q2);
            end
            if(q0!=0) nonzero=nonzero+1;
            n=n+1;
        end
    endtask

    initial begin
        repeat(4) @(negedge clk); rst=0;
        b_enable[2:0]=3'b111;
        gate=1; b_gate[2:0]=3'b111;
        repeat(512) frame();
        gate=0; b_gate[2:0]=3'b000;
        repeat(31300) begin frame(); if(n%8000==0)begin $display("PROGRESS release frame=%0d",n);$fflush();end end
        if(nonzero<400) $fatal(1,"bank did not sound");
        if(q0!=0 || q1!=0 || q2!=0) $fatal(1,"release residue");
        gate=1; b_gate[2:0]=3'b111;
        repeat(64) frame();
        if(q0==0) $fatal(1,"retrigger failed");
        if(bad!=0) $fatal(1,"bank differs from reference engines");
        $display("PASS tb_piano_bank: %0d frames, zero mismatches on 3 voices", n);
        $finish;
    end
endmodule
