`timescale 1ns/1ps
module tb_opt_heatmap;
 GSR GSR(.GSRI(1'b1));
    reg clk=0,rst=1;always #5 clk=~clk;
    reg [13:0] x=0,y=0;
    reg [863:0] delta=0;reg [107:0] oor=0;
    reg [8:0] ready=0,fault=0;reg [17:0] reason=0;
    wire [23:0] color,ref_color;wire region,ref_region;
    touch_heatmap dut(clk,rst,x,y,delta,oor,ready,fault,reason,color,region);
    reference_heatmap ref_dut(clk,rst,x,y,delta,oor,ready,fault,reason,ref_color,ref_region);
    integer checks=0,age=0,px,py,i,mode;
    reg [31:0] random_state=32'h76543210;
    always @(posedge clk)begin
        #1;
        if(rst)age=0;else age=age+1;
        if(age>8)begin
            if(region!==ref_region || color!==ref_color)
                $fatal(1,"heatmap cycle/pixel mismatch x=%d y=%d got=%h ref=%h",x,y,color,ref_color);
            checks=checks+1;
        end
    end
    initial begin
        repeat(3)@(negedge clk);rst=0;
        for(mode=0;mode<3;mode=mode+1)begin
            ready=mode==0 ? 9'h1ff : 9'h155;fault=mode==2 ? 9'h0aa : 0;
            oor=mode==1 ? {108{1'b1}} : 0;reason=18'h24924;
            for(i=0;i<108;i=i+1)delta[i*8 +: 8]=(i*17+mode*31)%256;
            for(py=0;py<362;py=py+1)for(px=0;px<642;px=px+1)begin
                @(negedge clk);x=px;y=py;
            end
        end
        // Include arbitrary coordinates, reset reentry and status transitions.
        for(i=0;i<10000;i=i+1)begin
            @(negedge clk);
            random_state={random_state[30:0],random_state[31]^random_state[21]^random_state[1]^random_state[0]};
            x=random_state[13:0];y=random_state[27:14];
            ready=random_state[8:0];fault=random_state[17:9];reason=random_state[17:0];
            rst=(i%1000==0);
        end
        @(negedge clk);rst=0;repeat(12)@(negedge clk);
        $display("PASS lossless heatmap: %0d cycle-aligned comparisons, unchanged eight-cycle display pipeline",checks);$finish;
    end
endmodule
