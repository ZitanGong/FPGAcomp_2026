module velocity_gain_probe(input clk,rst,ce,valid,input [20:0] gate,input [167:0] velocity,input [335:0] pcm,output [335:0] out,output done);
strike_gain #(.N(21)) g(.clk(clk),.rst(rst),.ce(ce),.valid(valid),.gate(gate),.velocity(velocity),.pcm(pcm),.out(out),.done(done));endmodule
