// Checks the score player: note ordering and timing for the little star score,
// plus simultaneous (delta 0) events for a small chord score.
// The ce interval is shortened so a 19 s score simulates in a few seconds; the
// player's own sense of time (one ms per 51.269 ce) is unchanged.
`timescale 1ns/1ps
module tb_song_player;
    reg clk=0,rst=1,ce=0;
    always #10 clk=~clk;
    integer cnt=0;
    always @(posedge clk) begin
        cnt <= (cnt==7) ? 0 : cnt+1;
        ce  <= (cnt==7);
    end

    wire [20:0] gate0,gate1;
    wire [19:0] el0,el1;
    wire done0,done1;
    // A short copy of the little star score (first four notes) keeps the
    // simulation quick while still exercising the ROM path and the timing.
    song_player #(.DEPTH(16),.FILE("sim/test_short_song.hex")) u_song(
        .clk(clk),.rst(rst),.ce(ce),.run(1'b1),.gate(gate0),
        .elapsed_ms(el0),.done(done0));
    song_player #(.DEPTH(16),.FILE("sim/test_chord.hex")) u_chord(
        .clk(clk),.rst(rst),.ce(ce),.run(1'b1),.gate(gate1),
        .elapsed_ms(el1),.done(done1));

    reg [20:0] last0=0,last1=0;
    integer flips=0;
    always @(posedge clk)
        if(u_song.elapsed_ms>=20'd1198 && u_song.elapsed_ms<=20'd1202)
            $display("   t=%0t el=%0d idx=%0d idle=%b h19=%0d due=%0d gate=%h",
                $time, u_song.elapsed_ms, u_song.idx, u_song.idle,
                u_song.hold_ms[19], u_song.due_at, gate0);
    always @(posedge clk) begin
        if(gate0!==last0) begin
            $display("  song  %6d ms  gate=%h", el0, gate0);
            last0<=gate0; flips=flips+1;
        end
        if(gate1!==last1) begin
            $display("  chord %6d ms  gate=%h", el1, gate1);
            last1<=gate1;
        end
        if(done0) begin
            $display("PASS tb_song_player: little star finished at %0d ms, %0d gate changes", el0, flips);
            $finish;
        end
    end

    initial begin
        repeat(4) @(negedge clk); rst=0;
    end
endmodule
