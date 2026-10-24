// Bundled-data mailbox: source holds the complete bus until next request.
// Acquire during vertical blank, publish once at visible-frame start.
// DIRECT_COMMIT=1 requires common reset assertion, as used by the matrix HDMI top.
module touch_snapshot_cdc #(parameter WIDTH=990,parameter DIRECT_COMMIT=0)(
    input src_clk, input src_rst, input [WIDTH-1:0] src_data,
    input dst_clk, input dst_rst, input request, input commit,
    output reg [WIDTH-1:0] front
);
    reg req, ack;
    reg [1:0] req_sync, ack_sync;
    reg [WIDTH-1:0] held, back;
    reg pending, back_valid;
    reg [1:0] settle;
    always @(posedge src_clk) begin
        if(src_rst) begin req_sync<=0; ack<=0; held<=0; end
        else begin
            req_sync<={req_sync[0],req};
            if(req_sync[1]!=ack) begin held<=src_data; ack<=req_sync[1]; end
        end
    end
    always @(posedge dst_clk) begin
        if(dst_rst) begin
            req<=0; ack_sync<=0; front<=0; back<=0;
            pending<=0; settle<=0; back_valid<=0;
        end else begin
            ack_sync<={ack_sync[0],ack};
            if(request && !pending) begin req<=~req; pending<=1; back_valid<=0; end
            if(pending && ack_sync[1]==req) begin
                if(settle==2) begin if(!DIRECT_COMMIT)back<=held; back_valid<=1; pending<=0; settle<=0; end
                else settle<=settle+1'b1;
            end
            if(commit && back_valid) begin front<=DIRECT_COMMIT?held:back; back_valid<=0; end
        end
    end
endmodule
