`timescale 1ns/1ps
module tb_touch_xy_view;
    reg clk=0,rst=1;
    always #5 clk=~clk;
    reg [13:0] x=0,y=0;
    reg [83:0] points=0;
    wire [23:0] color;
    wire region;
    reg [1:0] grid[0:230399];
    reg [23:0] colors[0:7];
    reg regions[0:7];
    reg [23:0] ink;
    integer xx,yy,k,checks=0,dx,dy,c;
    touch_xy_view dut(.clk(clk),.rst(rst),.x(x),.y(y),.points(points),.color(color),.region(region));
    always @(posedge clk) begin
        if(rst) begin
            for(k=0;k<8;k=k+1) begin colors[k]=24'h080c12;regions[k]=0;end
        end else begin
            for(k=7;k>0;k=k-1) begin colors[k]=colors[k-1];regions[k]=regions[k-1];end
            regions[0]=x>=640 && x<1280 && y<360;
            c=regions[0] ? grid[y*640+x-640] : 0;
            case(c)
                1:ink=24'h142838;2:ink=24'h365369;3:ink=24'hb6c8d5;default:ink=24'h080c12;
            endcase
            dx=$signed({1'b0,x})-640-64-100;
            dy=$signed({1'b0,y})-335+100;
            if((dx>=-6 && dx<=6 && dy>=-1 && dy<=1) || (dy>=-6 && dy<=6 && dx>=-1 && dx<=1)) ink=24'h00e5ff;
            colors[0]=ink;
            #1;
            if(region!==regions[7] || (region && color!==colors[7]))
                $fatal(1,"XY pipeline/ROM/dot mismatch x=%0d y=%0d expected=%h got=%h",x,y,colors[7],color);
            if(region) checks=checks+1;
        end
    end
    initial begin
        $readmemh("rom/touch_grid.hex",grid);
        points[20:0]={1'b1,10'd200,10'd200};
        repeat(3) @(negedge clk);rst=0;
        for(yy=0;yy<360;yy=yy+1)
            for(xx=638;xx<1282;xx=xx+1) begin x=xx;y=yy;@(negedge clk);end
        x=0;y=720;repeat(10) @(negedge clk);
        if(checks!=230400) $fatal(1,"missing XY pixels %0d",checks);
        $display("PASS XY renderer: 230400 grid/dot pixels, eight-cycle alignment, quadrant borders");$finish;
    end
endmodule
