`timescale 1ns/1ps
module tb_room_reverb;
reg clk=0,rst=1,iv=0,en=0;
reg signed[15:0]x=0;
reg[15:0]wet=0;
always #5 clk=~clk;
wire signed[15:0]y;wire ov,busy,over,active;wire[15:0]level;
room_reverb dut(clk,rst,iv,x,en,wet,y,ov,busy,over,active,level,2'd0,2'd1,,);
integer f,rc,r,e,w,v,expected,al,wl,n=0,k;
task reset_dut;begin rst=1;repeat(2)@(negedge clk);rst=0;end endtask
initial begin
    f=$fopen("sim_out/reverb/vectors.txt","r");
    if(!f)$fatal(1,"missing vectors");
    reset_dut();
    while(!$feof(f))begin
        rc=$fscanf(f,"%d %d %d %d %d %d %d\n",r,e,w,v,expected,al,wl);
        if(rc!=7)$fatal(1,"bad vector");
        if(r)reset_dut();
        en=e;wet=w;x=v;iv=1;
        @(negedge clk);iv=0;
        for(k=1;k<=9;k=k+1)begin
            if(ov)$fatal(1,"early valid");
            @(negedge clk);
        end
        if(!ov || y!==$signed(expected[15:0]) || active!==al[0] || level!==wl[15:0])
            $fatal(1,"sample %0d x%0d expected%0d got%0d valid%0b active%0b/%0d wet%0d/%0d",n,v,expected,y,ov,active,al,level,wl);
        if(over)$fatal(1,"unexpected overrun");
        @(negedge clk);if(ov)$fatal(1,"valid wider than one cycle");
        n=n+1;
    end
    $fclose(f);
    iv=1;@(negedge clk);@(negedge clk);iv=0;
    if(!over)$fatal(1,"missing collision fault");
    reset_dut();if(over)$fatal(1,"overrun reset");
    $display("PASS room reverb: %0d reference samples, latency9, collision/reset",n);
    $finish;
end
initial begin #100000000;$fatal(1,"timeout");end
endmodule
