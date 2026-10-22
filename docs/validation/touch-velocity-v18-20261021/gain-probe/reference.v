module reference_strike_gain #(
    parameter N=21
)(
    input clk, input rst, input ce,
    input [N-1:0] gate, input [N*8-1:0] velocity,
    input valid, input [N*16-1:0] pcm,
    output [N*16-1:0] out, output reg done
);
    reg [N-1:0] old_gate;
    reg [7:0] gain [0:N-1];
    reg signed [24:0] product [0:N-1];
    integer i;
    always @(posedge clk) begin
        if(rst) begin
            old_gate<=0; done<=0;
            for(i=0;i<N;i=i+1) begin gain[i]<=128; product[i]<=0; end
        end else begin
            done<=valid;
            if(ce) begin
                old_gate<=gate;
                for(i=0;i<N;i=i+1)
                    if(gate[i] && !old_gate[i])
                        gain[i]<=velocity[i*8 +: 8]>128 ? 8'd128 : velocity[i*8 +: 8];
            end
            if(valid) for(i=0;i<N;i=i+1)
                product[i]<=$signed(pcm[i*16 +: 16])*$signed({1'b0,gain[i]});
        end
    end
    genvar g;
    generate for(g=0;g<N;g=g+1) begin: OUT
        wire signed [24:0] rounded=product[g]+25'sd64-(product[g][24] ? 25'sd1 : 25'sd0);
        assign out[g*16 +: 16]=rounded[22:7];
    end endgenerate
endmodule
