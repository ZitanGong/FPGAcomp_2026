// Four independent legato voices bound to stable IDs from the ten-track
// frontend. Targets update per voice; PUBLISH commits gates after all targets
// are ready. Crossing keys never retriggers the existing voices.
// Valid coordinates and per-track velocity are sampled on frontend.done.
module matrix_expression(
    input clk,input rst,input enable,input ce,input update,
    input [209:0] points,input [79:0] track_velocity,
    output reg [3:0] gate,output reg [127:0] target,
    output reg [31:0] velocity,output reg busy,output reg done,
    output reg overrun,input[1:0]layout,output reg[34:0]display_keys
);
    localparam IDLE=0,KEEP=1,ALLOC=2,READ_POINT=3,READ_POS=4,
        PITCH=5,OCTAVE=6,READ_FCW=7,STORE=8,PUBLISH=9,SUM_PITCH=10,CLAMP_PITCH=11;
    reg [3:0] state,scan;
    reg [1:0] slot;
    reg [209:0] snapshot;
    reg [79:0] velocity_snapshot;
    wire [20:0] point[0:9];
    wire [7:0] gain[0:9];
    genvar g;
    generate for(g=0;g<10;g=g+1)begin: records
        assign point[g]=snapshot[g*21 +: 21];
        assign gain[g]=velocity_snapshot[g*8 +: 8];
    end endgenerate
    reg [3:0] track[0:3];
    reg [3:0] live,new_voice,reuse_ready;
    reg [9:0] used;
    reg [12:0] anchor_pitch[0:3];
    reg [10:0] anchor_position[0:3];
    reg[10:0]held_position[0:3];reg[2:0]anchor_row[0:3],held_row[0:3];
    reg[1:0]last_layout;
    reg[5:0]note_index[0:3];integer dk;
    always @*begin
        display_keys=0;
        for(dk=0;dk<4;dk=dk+1)if(gate[dk] && note_index[dk]<35)display_keys[note_index[dk]]=1;
    end
    reg [20:0] point_q;
    reg [7:0] gain_q;
    reg [10:0] position_rom[0:1023] /* synthesis syn_romstyle="block_rom" */;
    reg [31:0] octave_rom[0:2047] /* synthesis syn_romstyle="block_rom" */;
    reg [10:0] position_q,octave_address;
    reg [31:0] octave_q;
    reg [12:0] pitch_q;reg signed[14:0]anchor_delta,row_delta,moving_q;reg[10:0]pos_delta;
    reg [1:0] octave_shift;
    initial begin
        $readmemh("rom/expression_position_v19.hex",position_rom);
        $readmemh("rom/expression_octave_v19.hex",octave_rom);
    end
    always @(posedge clk)begin
        position_q<=position_rom[point_q[19:10]];
        octave_q<=octave_rom[octave_address];
    end
    wire [12:0] x7=({3'd0,point_q[19:10]}<<3)-{3'd0,point_q[19:10]};
    function [3:0] semitone;
        input [2:0] col;
        begin case(col)
            0:semitone=0;1:semitone=2;2:semitone=4;3:semitone=5;
            4:semitone=7;5:semitone=9;default:semitone=11;
        endcase end
    endfunction
    wire[2:0]raw_row=layout==2 ? (point_q[9:0]<144?0:point_q[9:0]<288?1:point_q[9:0]<432?2:3) :
      layout==1 ? (point_q[9:0]<116?0:point_q[9:0]<231?1:point_q[9:0]<346?2:point_q[9:0]<461?3:4) :
      (point_q[9:0]<192?0:point_q[9:0]<384?1:2);
    function[12:0]edge5;input[3:0]v;begin case(v)
      0:edge5=0;1:edge5=115;2:edge5=230;3:edge5=345;4:edge5=460;default:edge5=576;endcase end endfunction
    wire[12:0]rr={10'd0,held_row[slot]},rn=rr+13'd1;
    wire[12:0]row_top=layout==2 ? (rr<<7)+(rr<<4) : layout==1 ? edge5({1'b0,held_row[slot]}) : (rr<<7)+(rr<<6);
    wire[12:0]row_bottom=layout==2 ? (rn<<7)+(rn<<4) : layout==1 ? edge5({1'b0,held_row[slot]}+4'd1) : (rn<<7)+(rn<<6);
    wire[2:0]row=point_q[9:0]+13'd6>=row_top && point_q[9:0]<row_bottom+6 ? held_row[slot] : raw_row;
    wire[5:0]row_note=layout==2?{raw_row,3'd0}:layout==1?({raw_row,3'd0}-{3'd0,raw_row}):({raw_row,3'd0}+{raw_row,2'd0});
    wire[5:0]onset_note=row_note+(layout==2?{1'b0,point_q[19:17]}:layout==1?{1'b0,x7[12:10]}:semitone(x7[12:10]));
    wire[12:0]gx=x7;
    wire[10:0]position=layout==2 ? {1'b0,point_q[19:10]}+11'd128 : layout==1 ? {1'b0,gx[12:3]}+11'd128 : position_q;
    wire signed[12:0]position_change=$signed({2'b0,position})-$signed({2'b0,held_position[slot]});
    // Schmitt deadband in logarithmic pitch units (~4.7 cents), followed by
    // the existing sample-rate smoother. It does not continuously change gain.
    wire[10:0]stable_position=(position_change>6 || position_change< -6)?position:held_position[slot];
    wire signed[4:0]row_change=$signed({2'b0,row})-$signed({2'b0,anchor_row[slot]});
    wire signed[14:0]row_ext={{10{row_change[4]}},row_change};
    wire signed[14:0]row_pitch=layout==2?(row_ext<<<10):layout==1?((row_ext<<<10)-(row_ext<<<7)):((row_ext<<<10)+(row_ext<<<9));
    wire[12:0]limit_pitch=layout==2?3968:layout==1?4352:4480;
    wire signed [14:0] moving_pitch=$signed({2'b00,anchor_pitch[slot]})
        +$signed({4'b0000,stable_position})-$signed({4'b0000,anchor_position[slot]})+row_pitch;
    wire [2:0] free_slot=!live[0] && reuse_ready[0] ? 0 :
        !live[1] && reuse_ready[1] ? 1 : !live[2] && reuse_ready[2] ? 2 :
        !live[3] && reuse_ready[3] ? 3 : 4;
    integer i;
    always @(posedge clk)begin
        if(rst || !enable || layout!=last_layout)begin
            last_layout<=layout;
            state<=IDLE;scan<=0;slot<=0;snapshot<=0;velocity_snapshot<=0;
            gate<=0;target<=0;velocity<={4{8'd128}};busy<=0;done<=0;overrun<=0;
            live<=0;new_voice<=0;reuse_ready<=4'hf;used<=0;
            point_q<=0;gain_q<=128;anchor_delta<=0;row_delta<=0;moving_q<=0;pos_delta<=0;pitch_q<=0;octave_address<=0;octave_shift<=0;
            for(i=0;i<4;i=i+1)begin track[i]<=0;anchor_pitch[i]<=0;anchor_position[i]<=0;held_position[i]<=0;anchor_row[i]<=0;held_row[i]<=0;note_index[i]<=0;end
        end else begin
            done<=0;overrun<=update && busy;
            // A recycled slot must have presented gate=0 on a real audio CE.
            if(ce)reuse_ready<=~gate;
            case(state)
                IDLE:if(update)begin
                    snapshot<=points;velocity_snapshot<=track_velocity;
                    busy<=1;used<=0;new_voice<=0;slot<=0;state<=KEEP;
                end
                KEEP:begin
                    if(live[slot] && point[track[slot]][20])used[track[slot]]<=1;
                    else live[slot]<=0;
                    if(slot==3)begin scan<=0;state<=ALLOC;end else slot<=slot+1'b1;
                end
                ALLOC:begin
                    if(point[scan][20] && !used[scan] && free_slot<4)begin
                        track[free_slot]<=scan;live[free_slot]<=1;
                        new_voice[free_slot]<=1;used[scan]<=1;
                    end
                    if(scan==9)begin slot<=0;state<=READ_POINT;end else scan<=scan+1'b1;
                end
                READ_POINT:begin
                    point_q<=point[track[slot]];gain_q<=gain[track[slot]];state<=READ_POS;
                end
                READ_POS:state<=PITCH;
                PITCH:begin
                    if(live[slot])begin
                        if(new_voice[slot])begin
                            anchor_pitch[slot]<={onset_note,7'd0};anchor_position[slot]<=position;
                            held_position[slot]<=position;anchor_row[slot]<=raw_row;held_row[slot]<=raw_row;
                            pitch_q<={onset_note,7'd0};
                        end else begin
                            anchor_delta<=$signed({2'b00,anchor_pitch[slot]})-$signed({4'b0000,anchor_position[slot]});row_delta<=row_pitch;pos_delta<=stable_position;
                            held_position[slot]<=stable_position;held_row[slot]<=row;
                        end
                    end
                    state<=live[slot] && !new_voice[slot]?SUM_PITCH:OCTAVE;
                end
                SUM_PITCH:begin moving_q<=anchor_delta+row_delta+$signed({4'b0000,pos_delta});state<=CLAMP_PITCH;end
                CLAMP_PITCH:begin pitch_q<=moving_q<0?13'd0:moving_q>$signed({2'b0,limit_pitch})?limit_pitch:moving_q[12:0];state<=OCTAVE;end
                OCTAVE:begin
                    if(pitch_q>=3072)begin octave_address<=pitch_q-3072;octave_shift<=2;end
                    else if(pitch_q>=1536)begin octave_address<=pitch_q-1536;octave_shift<=1;end
                    else begin octave_address<=pitch_q[10:0];octave_shift<=0;end
                    state<=READ_FCW;
                end
                READ_FCW:state<=STORE;
                STORE:begin
                    // Keep the last pitch on release so its envelope tail is not retuned.
                    if(live[slot])begin target[slot*32 +: 32]<=octave_q<<octave_shift;velocity[slot*8 +: 8]<=gain_q;note_index[slot]<=(pitch_q+13'd64)>>7;end
                    if(slot==3)state<=PUBLISH;else begin slot<=slot+1'b1;state<=READ_POINT;end
                end
                PUBLISH:begin gate<=live;done<=1;busy<=0;state<=IDLE;end
                default:begin gate<=0;live<=0;busy<=0;state<=IDLE;end
            endcase
        end
    end
endmodule
