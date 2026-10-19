module touch_xy_view(
    input clk,input rst,input [13:0] x,input [13:0] y,
    input [83:0] points,output [23:0] color,output region
);
    reg [1:0] grid [0:230399] /* synthesis syn_romstyle="block_rom" */;
    initial $readmemh("rom/touch_grid.hex",grid);
    reg [9:0] ax,ay;
    reg [17:0] addr;
    reg [1:0] code;
    reg signed [11:0] dx [0:3],dy [0:3];
    reg [3:0] active,dot;
    reg [7:0] reg_pipe;
    reg [23:0] rgb [3:7];
    reg [23:0] ink;
    integer i,k;
    always @* begin
        case(code)
            1:ink=24'h142838;
            2:ink=24'h365369;
            3:ink=24'hb6c8d5;
            default:ink=24'h080c12;
        endcase
        if(dot[0]) ink=24'h00e5ff;
        if(dot[1]) ink=24'hffcc55;
        if(dot[2]) ink=24'hff6688;
        if(dot[3]) ink=24'h91ff77;
    end
    always @(posedge clk) begin
        if(rst) begin
            ax<=0;ay<=0;addr<=0;code<=0;reg_pipe<=0;active<=0;dot<=0;
            for(i=0;i<4;i=i+1) begin dx[i]<=0;dy[i]<=0;end
            for(k=3;k<8;k=k+1) rgb[k]<=24'h080c12;
        end else begin
            // Eight stages, matching the heatmap and video sync delay.
            ax<=x>=640 && x<1280 ? x-640 : 14'd0;
            ay<=y<360 ? y : 14'd0;
            reg_pipe<={reg_pipe[6:0],x>=640 && x<1280 && y<360};
            addr<=(ay<<9)+(ay<<7)+ax;
            for(i=0;i<4;i=i+1) begin
                dx[i]<=$signed({2'b00,ax})-12'sd64-$signed({3'b000,points[i*21+11 +: 9]});
                dy[i]<=$signed({2'b00,ay})-12'sd335+$signed({3'b000,points[i*21+1 +: 9]});
                active[i]<=points[i*21+20];
                dot[i]<=active[i] && ((dx[i]>=-6 && dx[i]<=6 && dy[i]>=-1 && dy[i]<=1) ||
                                       (dy[i]>=-6 && dy[i]<=6 && dx[i]>=-1 && dx[i]<=1));
            end
            code<=grid[addr];
            rgb[3]<=ink;
            for(k=4;k<8;k=k+1) rgb[k]<=rgb[k-1];
        end
    end
    assign color=rgb[7];
    assign region=reg_pipe[7];
endmodule
