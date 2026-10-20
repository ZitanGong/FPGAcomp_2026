`timescale 1ns/1ps
module tb_video_commit_equivalence;
    reg clk=0,rst=1;always #5 clk=~clk;
    wire [13:0] h,v,x,y;wire den;
    video_timing_ctrl dut(.pixel_clock(clk),.reset(rst),.ext_sync(1'b0),
        .timing_h_pos(h),.timing_v_pos(v),.pixel_x(x),.pixel_y(y),.video_den(den));
    wire old_commit=den && x==0 && y==0;
    wire new_commit=h==260 && v==25;
    integer i,commits=0;
    initial begin
        repeat(4)@(negedge clk);rst=0;
        for(i=0;i<1650*750+8;i=i+1)begin
            @(posedge clk);#1;
            if(old_commit!==new_commit)$fatal(1,"snapshot commit differs h=%0d v=%0d x=%0d y=%0d den=%b",h,v,x,y,den);
            if(new_commit)commits=commits+1;
            @(negedge clk);
        end
        if(commits!=1)$fatal(1,"wrong commits per frame %0d",commits);
        $display("PASS snapshot commit: all1237508 raster cycles, blanking/wrap/visible boundaries, same single commit cycle");$finish;
    end
endmodule
