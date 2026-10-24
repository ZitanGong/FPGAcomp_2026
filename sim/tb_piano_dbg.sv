// Frame-by-frame internal state dump: reference piano_modal (key 0) versus the
// shared engine in piano_bank (voice 0). Used to locate the first divergence.
`timescale 1ns/1ps
module tb_piano_dbg;
    GSR GSR(.GSRI(1'b1));
    reg clk=0,rst=1,ce=0,gate=0;
    always #10 clk=~clk;
    localparam [31:0] FCW = 32'd21949333;

    wire signed [15:0] ref_pcm; wire rb;
    piano_modal #(.MODE_FILE("rom/piano_00.hex"),.SINE_FILE("rom/piano_sine.hex"),
                  .NOISE_SEED(16'hace1 ^ 16'd293)) u_ref(
        .clk(clk),.rst(rst),.ce(ce),.enable(1'b1),.gate(gate),.fcw(FCW),
        .pcm(ref_pcm),.busy(rb));

    reg [20:0] b_gate=0,b_enable=0;
    wire [21*16-1:0] b_pcm;
    piano_bank #(.NVOX(21),.VPV(3)) u_bank(
        .clk(clk),.rst(rst),.ce(ce),
        .v_gate(b_gate),.v_enable(b_enable),
        .v_fcw({21{FCW}}),.v_pcm(b_pcm));

    integer n=0;
    task frame;
        begin
            @(negedge clk); ce=1;
            @(negedge clk); ce=0;
            repeat(1010) @(negedge clk);
            $display("f%0d ref p0=%h acc=%h gain=%h nz=%h pcm=%h | bankctx p0=%h acc=%h gain=%h nz=%h pcm=%h",
                n,
                u_ref.phases[0], u_ref.accumulator, u_ref.frame_gain, u_ref.noise_lfsr, u_ref.pcm,
                u_bank.ENG[0].ctxm[0][31:0], u_bank.ENG[0].ctxm[17][101:80],
                u_bank.ENG[0].ctxm[17][79:64], u_bank.ENG[0].ctxm[16][89:74],
                u_bank.ENG[0].pcm_hold[0]);
            n=n+1;
            if(n>=8) $finish;
        end
    endtask

    initial begin
        repeat(4) @(negedge clk); rst=0;
        b_enable[0]=1;
        gate=1; b_gate[0]=1;
        repeat(8) frame();
    end
endmodule
