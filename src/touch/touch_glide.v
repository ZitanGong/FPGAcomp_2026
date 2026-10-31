module touch_glide #(parameter VOICES=4)(
    input clk,input rst,input ce,input [VOICES-1:0] gate,
    input [VOICES*32-1:0] target,output [VOICES*32-1:0] fcw
);
    reg [VOICES-1:0] last_gate;
    reg [31:0] pitch [0:VOICES-1];
    genvar g;
    generate for(g=0;g<VOICES;g=g+1) begin: G
        wire signed [32:0] diff=$signed({1'b0,target[g*32 +: 32]})-$signed({1'b0,pitch[g]});
        // floor((63*previous+target)/64) equals previous+floor(diff/64).
        // Target enters only the final adder, not two serial carry chains.
        wire [37:0] previous63=({6'd0,pitch[g]}<<6)-{6'd0,pitch[g]};
        wire [37:0] weighted=previous63+{6'd0,target[g*32+:32]};
        assign fcw[g*32 +: 32]=pitch[g];
        always @(posedge clk) begin
            if(rst) begin pitch[g]<=0;last_gate[g]<=0;end
            else if(ce) begin
                last_gate[g]<=gate[g];
                if(gate[g]) begin
                    if(!last_gate[g] || (diff<64 && diff>-64)) pitch[g]<=target[g*32 +: 32];
                    else pitch[g]<=weighted[37:6];
                end
            end
        end
    end endgenerate
endmodule

