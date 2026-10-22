`timescale 1ns/1ps
module tb_touch_velocity_gain;
    reg clk=0,rst=1,ce=0,valid=0;
    always #10 clk=~clk;
    reg [1:0] gate=0;
    reg [15:0] velocity=16'h8080;
    reg [31:0] pcm={16'sd8192,-16'sd8192};
    wire [31:0] out;
    wire done;
    strike_gain #(.N(2)) dut(.clk(clk),.rst(rst),.ce(ce),.gate(gate),.velocity(velocity),.valid(valid),.pcm(pcm),.out(out),.done(done));
    task sample(input integer a,input integer b);
        begin
            @(negedge clk);valid=1;@(negedge clk);
            if(!done || $signed(out[15:0])!==a || $signed(out[31:16])!==b)
                $fatal(1,"gain output got=%0d/%0d expected=%0d/%0d",$signed(out[15:0]),$signed(out[31:16]),a,b);
            valid=0;
        end
    endtask
    task tick;
        begin @(negedge clk);ce=1;@(negedge clk);ce=0;end
    endtask
    initial begin
        repeat(3)@(negedge clk);rst=0;
        gate=3;velocity={8'd96,8'd32};tick;sample(-2048,6144);
        // More pressure / same-key second finger does not re-strike a held key.
        velocity={8'd128,8'd128};tick;sample(-2048,6144);
        // No gain reset on release: the engine's existing tail remains scaled.
        gate=0;velocity=0;tick;sample(-2048,6144);
        // A new strike captures new gain; unity is bit-exact and >128 clamps.
        gate=3;velocity={8'd255,8'd128};tick;sample(-8192,8192);
        $display("PASS existing strike gain: independent onset velocity, held stability, preserved release tail, retrigger and unity clamp");$finish;
    end
endmodule
