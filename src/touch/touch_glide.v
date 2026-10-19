module touch_glide(
    input clk,input rst,input ce,input [3:0] gate,
    input [127:0] target,output [127:0] fcw
);
    reg [3:0] last_gate;
    reg [31:0] pitch [0:3];
    genvar g;
    generate for(g=0;g<4;g=g+1) begin: G
        wire signed [32:0] diff=$signed({1'b0,target[g*32 +: 32]})-$signed({1'b0,pitch[g]});
        wire signed [32:0] step=diff>>>6;
        assign fcw[g*32 +: 32]=pitch[g];
        always @(posedge clk) begin
            if(rst) begin pitch[g]<=0;last_gate[g]<=0;end
            else if(ce) begin
                last_gate[g]<=gate[g];
                if(gate[g]) begin
                    if(!last_gate[g] || (diff<64 && diff>-64)) pitch[g]<=target[g*32 +: 32];
                    else pitch[g]<=$signed({1'b0,pitch[g]})+step;
                end
            end
        end
    end endgenerate
endmodule

