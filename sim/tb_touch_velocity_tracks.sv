`timescale 1ns/1ps
module tb_touch_velocity_tracks;
    parameter PIPELINED=1;
    parameter FILM=0;
    `include "src/touch/touch_patch_tables.vh"
    reg clk=0,rst=1,start=0;
    always #10 clk=~clk;
    reg [3:0] count=0;
    reg [863:0] delta=0;
    reg [1079:0] patches=0;
    wire done,busy,error,done0,busy0,error0;
    wire [209:0] points,owners,points0,owners0;
    wire [159:0] strength,strength0;
    wire [20:0] notes,onbits,offbits,notes0,onbits0,offbits0;
    wire [19:0] cycles,cycles0;
    wire [167:0] velocity;
    touch_patch_tracks #(.FILM(FILM),.PIPELINED(PIPELINED),.VELOCITY_EN(1)) dut(
        .clk(clk),.rst(rst),.start(start),.count(count),.delta(delta),.patches(patches),
        .done(done),.busy(busy),.error(error),.points(points),.owners(owners),.strength(strength),
        .notes(notes),.note_on(onbits),.note_off(offbits),.cycles(cycles),.velocity(velocity));
    touch_patch_tracks #(.PIPELINED(PIPELINED),.VELOCITY_EN(0)) fixed(
        .clk(clk),.rst(rst),.start(start),.count(count),.delta(delta),.patches(patches),
        .done(done0),.busy(busy0),.error(error0),.points(points0),.owners(owners0),.strength(strength0),
        .notes(notes0),.note_on(onbits0),.note_off(offbits0),.cycles(cycles0),.velocity());
    always @(negedge clk) if(!rst)begin
        if({done,busy,error,points,owners,strength,notes,onbits,offbits,cycles} !==
           {done0,busy0,error0,points0,owners0,strength0,notes0,onbits0,offbits0,cycles0})
            $fatal(1,"velocity changed position, ownership, gates or processing cycles");
    end
    function integer curve(input integer peak);
        curve=FILM ? (peak<=8 ? 32 : peak>=40 ? 128 : 32+(peak-8)*3) : (peak<=16 ? 32 : peak>=80 ? 128 : 32+(peak-16)*3/2);
    endfunction
    integer cases=0;
    task submit;
        integer j,ch,k,n,rank,charge,peak,sx,sy,sw,xy,x,y,key,gain;
        reg [167:0] expected;
        begin
            expected=0;
            for(j=0;j<count;j=j+1)begin
                peak=0;sx=0;sy=0;sw=0;
                for(ch=0;ch<108;ch=ch+1)if(patches[j*108+ch])begin
                    n=0;rank=0;
                    for(k=0;k<count;k=k+1)if(patches[k*108+ch])begin n=n+1;if(k<j)rank=rank+1;end
                    charge=(delta[ch*8 +: 8]*256)/n;
                    if(rank<(delta[ch*8 +: 8]*256)%n)charge=charge+1;
                    if(charge/256>peak)peak=charge/256;
                    xy=patch_xy(ch);sw=sw+charge;
                    sx=sx+charge*((xy>>10)&1023);sy=sy+charge*(xy&1023);
                end
                if(sw>0)begin
                    x=sx/sw;y=sy/sw;key=(y>=384 ? 2 : y>=192 ? 1 : 0)*7+x*7/1024;
                    gain=curve(peak);
                    if(gain>expected[key*8 +: 8])expected[key*8 +: 8]=gain;
                end
            end
            @(negedge clk);start=1;@(negedge clk);start=0;
            wait(done);@(negedge clk);
            if(error || velocity!==expected)$fatal(1,"velocity case %0d got=%h expected=%h",cases,velocity,expected);
            cases=cases+1;
        end
    endtask
    task reset_tracks;
        begin @(negedge clk);rst=1;repeat(3)@(negedge clk);rst=0;end
    endtask
    integer p,j,ch;
    initial begin
        reset_tracks;
        // Exhaust the 8-bit response range, including floor and unity clamp.
        count=1;patches=1<<16;
        for(p=1;p<256;p=p+1)begin delta=0;delta[16*8 +: 8]=p;submit;end
        // Controlled allocator input: two owners share one electrode. This is
        // an arithmetic test, not a claim of physical two-finger resolution.
        reset_tracks;count=2;patches=(1080'd1<<16)|(1080'd1<<(108+16));
        for(p=1;p<256;p=p+1)begin delta=0;delta[16*8 +: 8]=p;submit;end
        // Up to ten separate candidates with distinct amplitudes, then release.
        reset_tracks;count=10;patches=0;delta=0;
        for(j=0;j<10;j=j+1)begin ch=j*3;patches[j*108+ch]=1;delta[ch*8 +: 8]=20+j*8;end
        submit;submit;count=0;patches=0;delta=0;submit;
        // Invalid capacity releases all published notes and velocity.
        count=11;@(negedge clk);start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
        if(!error || notes!=0 || velocity!=0)$fatal(1,"error did not release gates/velocity");
        count=0;submit;
        $display("PASS touch velocity: %0d cases, exhaustive curve, exact shared charge, same-key max, ten candidates, recovery; position/gates/cycles unchanged PIPELINED=%0d",cases,PIPELINED);
        $finish;
    end
    initial begin #100000000;$fatal(1,"velocity tracker timeout");end
endmodule
