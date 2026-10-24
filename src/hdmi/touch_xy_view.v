module touch_xy_view #(parameter MAX_TOUCH=4)(
    input clk,input rst,input [13:0] x,input [13:0] y,
    input [MAX_TOUCH*21-1:0] points,input [11:0] status,output [23:0] color,output region
);
    reg [9:0] ax,ay;
    reg [17:0] addr;
    wire [1:0] grid_code;
    generate if(MAX_TOUCH>4)begin: tiled_grid
        reg [7:0] map[0:3599] /* synthesis syn_romstyle="block_rom" */;
        reg [1:0] pixels[0:16383] /* synthesis syn_romstyle="block_rom" */;
        reg [7:0] tile;
        reg [5:0] subpixel;
        reg [1:0] value;
        initial begin
            $readmemh("rom/touch_grid10_map.hex",map);
            $readmemh("rom/touch_grid10_pixels.hex",pixels);
        end
        wire [11:0] map_addr={ay[8:3],6'd0}+{2'd0,ay[8:3],4'd0}+{5'd0,ax[9:3]};
        always @(posedge clk)begin
            tile<=map[map_addr];
            subpixel<={ay[2:0],ax[2:0]};
            value<=pixels[{tile,subpixel}];
        end
        assign grid_code=value;
    end else begin: original_grid
        reg [1:0] grid[0:230399] /* synthesis syn_romstyle="block_rom" */;
        reg [1:0] value;
        initial $readmemh("rom/touch_grid.hex",grid);
        always @(posedge clk)value<=grid[addr];
        assign grid_code=value;
    end endgenerate
    reg signed [11:0] dx [0:MAX_TOUCH-1],dy [0:MAX_TOUCH-1];
    reg [MAX_TOUCH-1:0] active,dot;
    reg [7:0] reg_pipe;
    reg [23:0] rgb [3:7];
    reg [23:0] ink;
    reg status_s2,status_s3;
    reg [MAX_TOUCH-1:0] legend_s2,legend_s3;
    integer i,k;
    integer c;
    function [23:0] track_color;
        input integer id;
        begin case(id)
            0:track_color=24'h00e5ff;1:track_color=24'hffcc55;
            2:track_color=24'hff6688;3:track_color=24'h91ff77;
            4:track_color=24'hb599ff;5:track_color=24'hff984f;
            6:track_color=24'h58ffce;7:track_color=24'hff7aef;
            8:track_color=24'hcfff44;default:track_color=24'hffffff;
        endcase end
    endfunction
    always @* begin
        case(grid_code)
            1:ink=24'h142838;
            2:ink=24'h365369;
            3:ink=24'hb6c8d5;
            default:ink=24'h080c12;
        endcase
        for(c=0;c<MAX_TOUCH;c=c+1)if(dot[c])ink=track_color(c);
        for(c=0;c<MAX_TOUCH;c=c+1)if(MAX_TOUCH>4 && legend_s3[c])ink=track_color(c);
        if(MAX_TOUCH>4 && status_s3)
            ink=|status[11:9] ? 24'hff3344 : (&status[8:0]) ? 24'h44ee88 : 24'hffbb33;
    end
    always @(posedge clk) begin
        if(rst) begin
            ax<=0;ay<=0;addr<=0;reg_pipe<=0;active<=0;dot<=0;
            status_s2<=0;status_s3<=0;
            legend_s2<=0;legend_s3<=0;
            for(i=0;i<MAX_TOUCH;i=i+1) begin dx[i]<=0;dy[i]<=0;end
            for(k=3;k<8;k=k+1) rgb[k]<=24'h080c12;
        end else begin
            // Eight stages, matching the heatmap and video sync delay.
            ax<=x>=640 && x<1280 ? x-640 : 14'd0;
            ay<=y<360 ? y : 14'd0;
            reg_pipe<={reg_pipe[6:0],x>=640 && x<1280 && y<360};
            addr<=(ay<<9)+(ay<<7)+ax;
            status_s2<=ax>=12 && ax<24 && ay>=8 && ay<20;
            status_s3<=status_s2;
            legend_s3<=legend_s2;
            for(i=0;i<MAX_TOUCH;i=i+1) begin
                legend_s2[i]<=ax>=98+i*46 && ax<108+i*46 && ay>=39 && ay<43;
                dx[i]<=$signed({2'b00,ax})-12'sd64-$signed({3'b000,points[i*21+11 +: 9]});
                dy[i]<=$signed({2'b00,ay})-12'sd335+$signed({3'b000,points[i*21+1 +: 9]});
                active[i]<=points[i*21+20];
                dot[i]<=active[i] && ((dx[i]>=-6 && dx[i]<=6 && dy[i]>=-1 && dy[i]<=1) ||
                                       (dy[i]>=-6 && dy[i]<=6 && dx[i]>=-1 && dx[i]<=1));
            end
            rgb[3]<=ink;
            for(k=4;k<8;k=k+1) rgb[k]<=rgb[k-1];
        end
    end
    assign color=rgb[7];
    assign region=reg_pipe[7];
endmodule
