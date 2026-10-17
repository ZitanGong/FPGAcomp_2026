`timescale 1ns/1ps
module tb_touch_heatmap;
    reg clk=0,rst=1;
    always #5 clk=~clk;
    reg [13:0] x=0,y=0;
    reg [863:0] delta=0;
    reg [107:0] oor=0;
    reg [8:0] ready=9'h1ff,fault=0;
    reg [17:0] reason=0;
    wire [23:0] color;
    wire region;
    touch_heatmap dut(clk,rst,x,y,delta,oor,ready,fault,reason,color,region);
    integer px,py,fd,i,channel,seen[0:107],count;
    reg [23:0] expected;
    task sample;
        input integer sx,sy;
        begin
            @(negedge clk); x=sx; y=sy;
            repeat(8) @(posedge clk);
            #1;
        end
    endtask
    initial begin
        for(i=0;i<108;i=i+1) begin delta[i*8 +: 8]=i*2; seen[i]=0; end
        repeat(3) @(negedge clk); rst=0;
        // Verify every ROM pixel against its source channel, including gaps.
        fd=$fopen("sim_out/touch_heatmap.ppm","wb");
        $fwrite(fd,"P6\n640 360\n255\n");
        for(py=0;py<360;py=py+1) for(px=0;px<640;px=px+1) begin
            sample(px,py);
            if(!region) $fatal(1,"region latency mismatch");
            expected=24'h080c12;
            if(py>=16 && px>=16 && px<624) begin
                channel=dut.map_rom[((py-16)/2)*304+(px-16)/2];
                if(channel<108) begin
                    seen[channel]=1;
                    expected=dut.heat(delta[channel*8 +: 8]);
                end
            end else if(py>=4 && py<12 && px>=16 && px<154 && (px-16)%16<10)
                expected=24'h28e090;
            if(color!==expected) $fatal(1,"map/color at %0d,%0d: %h expected %h",px,py,color,expected);
            $fwrite(fd,"%c%c%c",color[23:16],color[15:8],color[7:0]);
        end
        $fclose(fd);
        count=0; for(i=0;i<108;i=i+1) count=count+seen[i];
        if(count!=104) $fatal(1,"only %0d electrodes rendered",count);
        sample(640,100); if(region) $fatal(1,"heatmap entered reserved quadrant");
        sample(100,360); if(region) $fatal(1,"heatmap entered bottom bars");
        fault[0]=1; sample(16,4); if(color!==24'hff3040) $fatal(1,"fault indicator");
        reason[1:0]=2; sample(16,4); if(color!==24'hffffff) $fatal(1,"configuration indicator");
        reason[1:0]=3; sample(16,4); if(color!==24'hff00ff) $fatal(1,"overcurrent indicator");
        reason[1:0]=1; fault[0]=0; sample(16,4); if(color!==24'hc08020) $fatal(1,"retry indicator");
        reason=0;
        if(dut.heat(8'd0)!==24'h000060 || dut.heat(8'd64)!==24'hffff00 || dut.heat(8'd128)!==24'hff0000)
            $fatal(1,"display gain endpoints");
        fault[0]=0; ready[0]=0; sample(16,4); if(color!==24'hc08020) $fatal(1,"boot indicator");
        $display("PASS every heatmap pixel, 104 electrodes, palette, region and status pipeline"); $finish;
    end
endmodule
