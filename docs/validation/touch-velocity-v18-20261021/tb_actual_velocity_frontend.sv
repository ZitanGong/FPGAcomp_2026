`timescale 1ns/1ps
module tb_actual_frontend;
GSR GSR(.GSRI(1'b1));
reg clk=0,rst=1;always #10 clk=~clk;
reg [1943:0] raw=0,cal[0:63];reg [2547:0] vec[0:89],v;
reg [8:0] fresh=0;wire [8:0] calibrated;wire [209:0] points;
reg [167:0] expected_velocity[0:89];wire [167:0] velocity;wire [20:0] notes;wire [2:0] error;wire done;
reg [209:0] mask;integer c,b,waits;
actual_velocity_frontend dut(.clk(clk),.rst(rst),.raw(raw),.ready(9'h1ff),.fault(9'd0),
.fresh(fresh),.oor(108'd0),.velocity(velocity),.points(points),.notes(notes),.calibrated(calibrated),.error(error),.done(done));
initial begin
    $readmemh("sim_out/touch-velocity-v18/expected-key-velocity.hex",expected_velocity);
    $display("START actual frontend gate replay");$fflush();
    $readmemh("sim_out/touch-patches-v15/calibration-vectors.hex",cal);
    $readmemh("sim_out/touch-patches-v15/gate-frontend-vectors.hex",vec);
    mask={210{1'b1}};for(b=0;b<210;b=b+1)if(b%21==0 || b%21==10)mask[b]=0;
    repeat(4)@(negedge clk);rst=0;
    for(c=0;c<64;c=c+1)begin
        raw=cal[c];fresh=511;@(negedge clk);fresh=0;repeat(335)@(negedge clk);
        if(c%8==7)begin $display("CAL actual frontend %0d calibrated=%h time=%0t",c,calibrated,$time);$fflush();end
    end
    if(calibrated!==511)$fatal(1,"actual frontend calibration failed %h",calibrated);
    for(c=0;c<90;c=c+1)begin
        v=vec[c];raw=v[1943:0];fresh=511;@(negedge clk);fresh=0;waits=0;
        while(!done && waits<250000)begin @(negedge clk);waits=waits+1;end
        if(velocity!==expected_velocity[c])$fatal(1,"gate velocity case=%0d got=%h expected=%h",c,velocity,expected_velocity[c]);
        if(!done || error!==0 || (points&mask)!==(v[2153:1944]&mask) || notes!==v[2544:2524])
            $fatal(1,"actual frontend mismatch case=%0d error=%h notes=%h/%h points=%h/%h",c,error,notes,v[2544:2524],points&mask,v[2153:1944]&mask);
        if(c%15==14)begin $display("MATCH actual raw frontend %0d",c);$fflush();end
        repeat(3)@(negedge clk);
    end
    $display("PASS actual full-netlist frontend: 64 distinct calibration commits, all90 raw snapshots, 190 coordinate bits, 21 notes and all 168 per-key velocity bits exact");$finish;
end
endmodule
