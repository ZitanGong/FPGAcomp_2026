`timescale 1ns/1ps
module tb_touch_patch_video;
 GSR GSR(.GSRI(1'b1));
    reg clk=0,rst=1;
    always #5 clk=~clk;
    reg [13:0] x=0,y=0;
    reg [209:0] points=0;
    reg [11:0] status=0;
    wire [23:0] color;
    wire region;
    reg [1:0] grid[0:230399];
    reg [23:0] colors[0:7];
    reg regions[0:7];
    reg [23:0] ink;
    integer xx,yy,k,i,checks=0,dx,dy,c,mode,fd,px,py;
    touch_xy_view dut(.clk(clk),.rst(rst),.x(x),.y(y),.points(points),.status(status),.color(color),.region(region));
    function [23:0] palette;
        input integer id;
        begin case(id)
            0:palette=24'h00e5ff;1:palette=24'hffcc55;2:palette=24'hff6688;
            3:palette=24'h91ff77;4:palette=24'hb599ff;5:palette=24'hff984f;
            6:palette=24'h58ffce;7:palette=24'hff7aef;8:palette=24'hcfff44;
            default:palette=24'hffffff;
        endcase end
    endfunction
    always @(posedge clk)begin
        if(rst)begin
            for(k=0;k<8;k=k+1)begin colors[k]=24'h080c12;regions[k]=0;end
        end else begin
            for(k=7;k>0;k=k-1)begin colors[k]=colors[k-1];regions[k]=regions[k-1];end
            regions[0]=x>=640 && x<1280 && y<360;
            c=regions[0] ? grid[y*640+x-640] : 0;
            case(c)
                1:ink=24'h142838;2:ink=24'h365369;3:ink=24'hb6c8d5;default:ink=24'h080c12;
            endcase
            for(i=0;i<10;i=i+1)begin
                px=(points[i*21+10 +: 10]>>1);py=(points[i*21 +: 10]>>1);
                dx=$signed({1'b0,x})-704-px;dy=$signed({1'b0,y})-335+py;
                if((dx>=-6 && dx<=6 && dy>=-1 && dy<=1) || (dy>=-6 && dy<=6 && dx>=-1 && dx<=1))ink=palette(i);
                if(x>=738+i*46 && x<748+i*46 && y>=39 && y<43)ink=palette(i);
            end
            if(x>=652 && x<664 && y>=8 && y<20)
                ink=|status[11:9] ? 24'hff3344 : (&status[8:0]) ? 24'h44ee88 : 24'hffbb33;
            colors[0]=ink;
            #1;
            if(region!==regions[7] || (region && color!==colors[7]))
                $fatal(1,"10-point video mismatch x=%0d y=%0d mode=%0d expected=%h got=%h",x,y,mode,colors[7],color);
            if(region)begin checks=checks+1;$fwrite(fd,"%c%c%c",color[23:16],color[15:8],color[7:0]);end
        end
    end
    initial begin
        $readmemh("rom/touch_grid10.hex",grid);
        for(i=0;i<10;i=i+1)begin
            points[i*21+20]=1;
            points[i*21+10 +: 10]=73+(i%7)*146;
            points[i*21 +: 10]=96+(i/7)*192;
        end
        for(mode=0;mode<3;mode=mode+1)begin
            if(mode==0)begin fd=$fopen("sim_out/touch-patches-v15/video-calibrating.ppm","wb");status=0;end
            else if(mode==1)begin fd=$fopen("sim_out/touch-patches-v15/video-ready.ppm","wb");status=12'h1ff;end
            else begin fd=$fopen("sim_out/touch-patches-v15/video-error.ppm","wb");status=12'h3ff;end
            $fwrite(fd,"P6\n640 360\n255\n");
            rst=1;repeat(3)@(negedge clk);rst=0;
            for(yy=0;yy<360;yy=yy+1)
                for(xx=638;xx<1282;xx=xx+1)begin x=xx;y=yy;@(negedge clk);end
            x=0;y=720;repeat(10)@(negedge clk);$fclose(fd);
        end
        if(checks!=3*230400)$fatal(1,"missing video pixels %0d",checks);
        $display("PASS 691200 pixels: ten independent colors, original 3x7 grid, eight-cycle pipeline, calibration/ready/error indicator");
        $finish;
    end
endmodule
