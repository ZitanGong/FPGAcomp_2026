// Offline score player: turns a song event table into gate pulses for the 21
// keys C3..B5. Every note is synthesised in real time by the existing engine;
// this module only schedules note-on / note-off times.
//
// Event word (see tools/midi_to_song.py):
//   [63:48] t_delta_ms  [47:40] note  [39:32] dur in 8 ms units
//   [31:24] velocity (unused today)  [23:16] flags  [15:0] reserved
// A zero word is a no-op, so the ROM can be padded to a power of two.
module song_player #(
    parameter integer DEPTH = 1024,
    // 256 bits = 32 characters: file paths longer than 16 characters would be
    // silently truncated by a narrower vector parameter.
    parameter [255:0] FILE = "rom/song_normal_no_more.hex"
)(
    input clk, input rst, input ce,
    input run,
    output reg [20:0] gate,
    output reg [19:0] elapsed_ms,
    output reg done
);
    reg [63:0] mem[0:DEPTH-1];
    initial $readmemh(FILE, mem);

    // One millisecond from the 51.27 kHz sample enable: each ce advances
    // 1000/51269 ms, accumulated in 1/51269 ms units so the tempo does not drift.
    localparam integer CE_PER_SEC = 51269;
    reg [16:0] ms_acc;
    wire ms_tick = (ms_acc >= CE_PER_SEC[16:0]);

    reg [19:0] due_at;          // absolute ms at which the next event fires
    reg [15:0] hold_ms [0:20];
    reg [10:0] idx;
    reg idle;
    integer j;
    always @* begin
        idle = 1'b1;
        for(j=0;j<21;j=j+1)
            if(hold_ms[j]!=16'd0) idle = 1'b0;
    end
    wire [63:0] ev = mem[idx];
    wire [15:0] ev_delta = ev[63:48];
    wire [7:0]  ev_note  = ev[47:40];
    wire [7:0]  ev_dur   = ev[39:32];

    integer i;
    always @(posedge clk) begin
        if(rst || !run) begin
            ms_acc<=17'd0; due_at<=20'd0; idx<=11'd0;
            elapsed_ms<=20'd0; gate<=21'd0; done<=1'b0;
            for(i=0;i<21;i=i+1) hold_ms[i]<=16'd0;
        end else begin
            if(ce) begin
                if(ms_tick) begin
                    ms_acc <= ms_acc + 17'd1000 - CE_PER_SEC[16:0];
                    elapsed_ms <= elapsed_ms + 1'b1;
                    for(i=0;i<21;i=i+1)
                        if(hold_ms[i]!=0) hold_ms[i] <= hold_ms[i]-1'b1;
                end else begin
                    ms_acc <= ms_acc + 17'd1000;
                end
            end

            // One event per clock once its due time has passed, so a chord
            // (delta 0) is loaded within a few clocks instead of being spread
            // over milliseconds. Comparing absolute times avoids any read/write
            // ordering hazard between the loader and the ms counter.
            if(elapsed_ms>=due_at && idx<DEPTH[10:0]) begin
                idx <= idx + 1'b1;
                // The delta in the word is the gap *before* this event, so the
                // next deadline accumulates on the previous one rather than on
                // the current time (which would fire everything one gap early).
                due_at <= due_at + ev_delta;
                if(ev_note>=8'd48 && ev_note<=8'd83 && ev_dur!=8'd0)
                    hold_ms[ev_note-8'd48] <= {ev_dur,3'b000};   // 8 ms units -> ms
            end

            for(i=0;i<21;i=i+1) gate[i] <= (hold_ms[i]!=16'd0);
            // Done means "table exhausted and the last notes have rung out", so
            // switching back to solo never cuts the final release short.
            done <= (idx>=DEPTH[10:0]) && idle;
        end
    end
endmodule
