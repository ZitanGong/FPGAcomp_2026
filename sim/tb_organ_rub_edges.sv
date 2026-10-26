`timescale 1ns/1ps
module tb_organ_rub_edges;
    reg clk=0,rst=1,ce=0,en=1,update=0;
    always #5 clk=~clk;
    reg[3:0]gate=0;reg[83:0]points=0;reg[127:0]target=0;
    wire[127:0]base;wire fault;
    organ_rub #(.MS_N(2),.QUIET_MS(4)) dut(clk,rst,ce,en,update,gate,points,target,base,fault);
    integer origin,x,k,w,dx,v,count=0,cycles,max_cycles=0,ratio;
    reg[31:0]p,prev;
    reg signed[63:0]ref_pitch,center,local_pitch,join_pitch;
    function[31:0]pitch_at(input integer pos);begin
        pitch_at=10000000+(pos<73?73:pos>950?950:pos)*3000;
    end endfunction
    task commit;begin
        @(negedge clk);update=1;@(negedge clk);update=0;cycles=0;
        while(dut.state!=0 && cycles<32)begin @(negedge clk);cycles=cycles+1;end
        if(cycles>=32 || fault)$fatal(1,"rub controller deadline");
        if(cycles>max_cycles)max_cycles=cycles;
    end endtask
    task sample;begin @(negedge clk);ce=1;@(negedge clk);ce=0;end endtask
    initial begin
        repeat(4)@(negedge clk);rst=0;
        for(origin=0;origin<1024;origin=origin+17)begin
            for(v=0;v<4;v=v+1)begin
                gate=0;sample();target=0;points=0;commit();
                gate=4'b1<<v;target[v*32+:32]=pitch_at(origin);
                points[v*21+:21]={1'b1,10'(origin),10'd288};commit();
                prev=0;
                for(x=0;x<1024;x=x+1)begin
                    p=pitch_at(x);
                    points[v*21+:21]={1'b1,10'(x),10'(x%576)};target[v*32+:32]=p;commit();
                    dx=x>origin?x-origin:origin-x;
                    w=dx<=16?0:dx>=48?32:dx-16;
                    ratio=dx<=2?0:dx<=16?(dx-2)*28:14*28;if(x<origin)ratio=-ratio;
                    center=pitch_at(origin);
                    local_pitch=center+(((center>>8)*ratio+64)>>>7);
                    join_pitch=x>=origin?(p>local_pitch?p:local_pitch):(p<local_pitch?p:local_pitch);
                    ref_pitch=local_pitch+(((join_pitch-local_pitch)*w)>>>5);
                    if(base[v*32+:32]!=ref_pitch)$fatal(1,"arithmetic origin%0d x%0d v%0d got%0d expected%0d",origin,x,v,base[v*32+:32],ref_pitch);
                    if(x!=0 && base[v*32+:32]<prev)$fatal(1,"nonmonotonic blend");
                    prev=base[v*32+:32];count=count+1;
                end
            end
        end
        // A release observed at a sample tick resets a reused voice even
        // when no empty touch frame was published in between.
        gate=0;sample();gate=1;points={63'd0,1'b1,10'd500,10'd100};target=128'd12345678;commit();
        if(base[31:0]!=12345678 || dut.ax[0]!=500)$fatal(1,"slot reuse stale anchor");
        points[0+:21]={1'b1,10'd600,10'd300};target=128'd13456789;commit();
        repeat(12)sample();commit();
        if(dut.ax[0]!=600 || base[31:0]!=13456789)$fatal(1,"glide settling anchor");
        en=0;@(negedge clk);target=128'h12345678abcde012345678abcdef01234;#1;
        if(base!==target)$fatal(1,"bypass");
        en=1;rst=1;@(negedge clk);rst=0;commit();
        if(base[31:0]!=target[31:0])$fatal(1,"reset stale state");
        $display("PASS organ rubbing edges: %0d signed arithmetic/monotonic cases, four slots, release/reuse, recenter, reset, bypass; max%0d clocks",count,max_cycles);$finish;
    end
    initial begin #100000000;$fatal(1,"edges timeout");end
endmodule
