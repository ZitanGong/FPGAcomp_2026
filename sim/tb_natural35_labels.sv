`timescale 1ns/1ps
module tb_natural35_labels;
    reg clk=0;
    always #5 clk=~clk;
    reg [13:0] x=0,y=0;
    wire golden,candidate;
    label_golden a(clk,x,y,golden);
    label_candidate b(clk,x,y,candidate);
    integer i,j,count=0;
    reg [31:0] seed=32'h35a09f71;

    task step(input [13:0] xx,yy);
        begin
            @(negedge clk);x=xx;y=yy;
            @(posedge clk);#1;
            if(count>2 && golden!==candidate)
                $fatal(1,"label mismatch cycle=%0d input=%0d,%0d old=%b new=%b",count,xx,yy,golden,candidate);
            count=count+1;
        end
    endtask

    initial begin
        for(j=675;j<=683;j=j+1)
            for(i=0;i<16384;i=i+1)step(i,j);
        for(j=0;j<16384;j=j+1)begin
            step(47,j);step(1235,j);
        end
        for(i=0;i<20000;i=i+1)begin
            seed=seed*32'd1664525+32'd1013904223;
            step(seed[13:0],seed[29:16]);
        end
        step(0,0);step(0,0);
        $display("PASS natural35 label equivalence cycles=%0d",count);
        $finish;
    end
endmodule
