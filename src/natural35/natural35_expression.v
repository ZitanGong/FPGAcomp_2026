// Four independent legato voices bound to stable IDs from the ten-track
// frontend. Targets update per voice; PUBLISH commits gates after all targets
// are ready. Crossing keys never retriggers the existing voices.
// Valid coordinates and per-track velocity are sampled on frontend.done.
module natural35_expression #(parameter VOICES=4)(
    input clk,input rst,input enable,input ce,input update,
    input [209:0] points,input [79:0] track_velocity,
    output reg [VOICES-1:0] gate,output reg [VOICES*32-1:0] target,
    output reg [VOICES*8-1:0] velocity,output reg busy,output reg done,
    output reg overrun,input[1:0]layout,output reg[34:0]display_keys,output[VOICES*6-1:0]voice_notes,
    output reg[VOICES*21-1:0]voice_points,
    input stepped,output reg[VOICES*6-1:0]chromatic_notes
);
    localparam IDLE=0,KEEP=1,ALLOC=2,READ_POINT=3,READ_POS=4,
        PITCH=5,OCTAVE=6,READ_FCW=7,STORE=8,PUBLISH=9,CLAMP_PITCH=11;
    reg [4:0] state;reg[3:0]scan;
    reg [$clog2(VOICES)-1:0] slot;
    wire [10:0] position;
    reg signed[14:0]filtered[0:VOICES-1];
    reg[12:0]start_x[0:VOICES-1],centre_x[0:VOICES-1],centre_y[0:VOICES-1];
    reg[8:0]before_x[0:VOICES-1],after_x[0:VOICES-1];reg[VOICES-1:0]absolute_x;
    reg[12:0]a_coord,a_start,a_centre,interval_before,interval_after;
    reg signed[14:0]lower_bound,upper_bound;reg direction;
    reg[12:0]distance_q,denominator,remainder,axis_value;
    reg[23:0]numerator,quotient;reg[4:0]divide_bit;
    reg signed[14:0]desired_q;
    wire[12:0]x_pitch=position<128?13'd0:position>1536?13'd1408:{2'b0,position}-13'd128;
    wire[12:0]trial={remainder[11:0],numerator[23]};
    wire signed[14:0]axis_result=direction?$signed({2'b0,a_centre})-$signed({2'b0,quotient[12:0]}):
        $signed({2'b0,a_centre})+$signed({2'b0,quotient[12:0]});
    function[8:0]step_before;input[2:0]col;begin
        step_before=(col==0 || col==3)?9'd128:9'd256;end endfunction
    function[8:0]step_after;input[2:0]col;begin
        step_after=(col==2 || col==6)?9'd128:9'd256;end endfunction
    wire signed [14:0] error_pitch=desired_q-filtered[slot];
    // <= 2.35 cents is held. Small motion gets half-error smoothing;
    // > 25 cents goes directly to the sample-rate interpolator.
    wire signed [14:0] filtered_next=(desired_q[6:0]==0 || error_pitch>32 || error_pitch< -32)?desired_q:
        (error_pitch>3 || error_pitch< -3)?filtered[slot]+(error_pitch>>>1):filtered[slot];
    reg [209:0] snapshot;
    reg [79:0] velocity_snapshot;
    wire [20:0] point[0:9];
    wire [7:0] gain[0:9];
    genvar g;
    generate for(g=0;g<10;g=g+1)begin: records
        assign point[g]=snapshot[g*21 +: 21];
        assign gain[g]=velocity_snapshot[g*8 +: 8];
    end endgenerate
    reg[VOICES-1:0]missing;
    reg[7:0]gap_age[0:VOICES-1];reg[20:0]last_point[0:VOICES-1];
    reg[$clog2(VOICES)-1:0]match_slot;reg[$clog2(VOICES+1)-1:0]best_slot;reg[10:0]best_distance;
    wire[9:0]mx=last_point[match_slot][19:10],my=last_point[match_slot][9:0];
    wire[9:0]sx=point[scan][19:10],sy=point[scan][9:0];
    wire[10:0]dx=mx>sx?{1'b0,mx}-{1'b0,sx}:{1'b0,sx}-{1'b0,mx};
    wire[10:0]dy=my>sy?{1'b0,my}-{1'b0,sy}:{1'b0,sy}-{1'b0,my};
    wire[10:0]match_distance=dx+dy;
    reg [3:0] track[0:VOICES-1];
    reg [VOICES-1:0] live,new_voice,reuse_ready;
    reg [9:0] used;
    reg[1:0]last_layout;
    reg[5:0]note_index[0:VOICES-1];integer dk;
    genvar vn; generate for(vn=0;vn<VOICES;vn=vn+1)begin: NOTE_IDS
 assign voice_notes[vn*6+:6]=note_index[vn];
 end endgenerate
    always @*begin
        display_keys=0;
        for(dk=0;dk<VOICES;dk=dk+1)if(gate[dk] && note_index[dk]<35)display_keys[note_index[dk]]=1;
    end
    reg [20:0] point_q;
    reg [7:0] gain_q;
    reg [10:0] position_rom[0:1023] /* synthesis syn_romstyle="block_rom" */;
    reg [31:0] octave_rom[0:2047] /* synthesis syn_romstyle="block_rom" */;
    reg [10:0] position_q,octave_address;
    reg [31:0] octave_q;
    reg [12:0] pitch_q;reg signed[14:0]moving_q;
    reg [2:0] octave_shift;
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
    wire[5:0]row_note=layout==2?{raw_row,3'd0}:layout==1?(6'd48-({raw_row,3'd0}+{raw_row,2'd0})):({raw_row,3'd0}+{raw_row,2'd0});
    wire[5:0]onset_note=row_note+(layout==2?{1'b0,point_q[19:17]}:layout==1?semitone(x7[12:10]):semitone(x7[12:10]));
    assign position=layout==2 ? {1'b0,point_q[19:10]}+11'd128 : position_q;
    wire[12:0]limit_pitch=layout==2?3968:layout==1?7552:4480;
    wire[12:0]clamped_pitch=moving_q<0?13'd0:moving_q>$signed({2'b0,limit_pitch})?limit_pitch:moving_q[12:0];
    wire[12:0]rounded_pitch=clamped_pitch+13'd64;
    reg [$clog2(VOICES+1)-1:0] free_slot; integer fs;
 always @*begin free_slot=VOICES;for(fs=VOICES-1;fs>=0;fs=fs-1)if(!live[fs] && reuse_ready[fs])free_slot=fs;end
 wire[VOICES-1:0]expired;genvar ex;generate for(ex=0;ex<VOICES;ex=ex+1)begin: EXPIRED
 assign expired[ex]=missing[ex] && gap_age[ex]==127;end endgenerate
function[5:0]white_index;input[5:0]semi;begin case(semi)
0:white_index=0;
1:white_index=0;
2:white_index=1;
3:white_index=1;
4:white_index=2;
5:white_index=3;
6:white_index=3;
7:white_index=4;
8:white_index=4;
9:white_index=5;
10:white_index=5;
11:white_index=6;
12:white_index=7;
13:white_index=7;
14:white_index=8;
15:white_index=8;
16:white_index=9;
17:white_index=10;
18:white_index=10;
19:white_index=11;
20:white_index=11;
21:white_index=12;
22:white_index=12;
23:white_index=13;
24:white_index=14;
25:white_index=14;
26:white_index=15;
27:white_index=15;
28:white_index=16;
29:white_index=17;
30:white_index=17;
31:white_index=18;
32:white_index=18;
33:white_index=19;
34:white_index=19;
35:white_index=20;
36:white_index=21;
37:white_index=21;
38:white_index=22;
39:white_index=22;
40:white_index=23;
41:white_index=24;
42:white_index=24;
43:white_index=25;
44:white_index=25;
45:white_index=26;
46:white_index=26;
47:white_index=27;
48:white_index=28;
49:white_index=28;
50:white_index=29;
51:white_index=29;
52:white_index=30;
53:white_index=31;
54:white_index=31;
55:white_index=32;
56:white_index=32;
57:white_index=33;
58:white_index=33;
59:white_index=34;
default:white_index=34;endcase end endfunction
    integer i;
    always @(posedge clk)begin
        if(rst || !enable || layout!=last_layout)begin
            last_layout<=layout;
            state<=IDLE;scan<=0;slot<=0;snapshot<=0;velocity_snapshot<=0;
            gate<=0;target<=0;velocity<={VOICES{8'd128}};busy<=0;done<=0;overrun<=0;voice_points<=0;chromatic_notes<=0;
            missing<=0;match_slot<=0;best_slot<=VOICES;best_distance<=65;live<=0;new_voice<=0;reuse_ready<={VOICES{1'b1}};used<=0;
            point_q<=0;gain_q<=128;moving_q<=0;pitch_q<=0;octave_address<=0;octave_shift<=0;
            absolute_x<=0;a_coord<=0;a_start<=0;a_centre<=0;
            interval_before<=0;interval_after<=0;lower_bound<=0;upper_bound<=0;direction<=0;
            distance_q<=0;denominator<=1;remainder<=0;axis_value<=0;
            numerator<=0;quotient<=0;divide_bit<=0;desired_q<=0;
            for(i=0;i<VOICES;i=i+1)begin gap_age[i]<=0;last_point[i]<=0;start_x[i]<=0;centre_x[i]<=0;centre_y[i]<=0;before_x[i]<=128;after_x[i]<=128;filtered[i]<=0;track[i]<=0;note_index[i]<=0;end
        end else begin
            done<=0;overrun<=update && busy;
            // A recycled slot must have presented gate=0 on a real audio CE.
            if(ce)reuse_ready<=~gate;
            if(ce)for(i=0;i<VOICES;i=i+1)if(missing[i])begin
                if(gap_age[i]==127)begin live[i]<=0;gate[i]<=0;missing[i]<=0;end
                else gap_age[i]<=gap_age[i]+1'b1;
            end
            case(state)
                IDLE:if(update)begin
                    snapshot<=points;velocity_snapshot<=track_velocity;
                    busy<=1;used<=0;new_voice<=0;slot<=0;state<=KEEP;
                end
                KEEP:begin
                    if(live[slot] && point[track[slot]][20])begin
                        live[slot]<=1;used[track[slot]]<=1;missing[slot]<=0;gap_age[slot]<=0;
                        last_point[slot]<=point[track[slot]];
                    end else if(live[slot] && !missing[slot])begin missing[slot]<=1;gap_age[slot]<=0;end
                    if(slot==VOICES-1)begin scan<=0;state<=ALLOC;end else slot<=slot+1'b1;
                end
                ALLOC:begin
                    match_slot<=0;best_slot<=VOICES;best_distance<=65;state<=13;
                end
                13:begin
                    if(point[scan][20] && !used[scan] && live[match_slot] && missing[match_slot] && match_distance<best_distance)begin
                        best_slot<={1'b0,match_slot};best_distance<=match_distance;
                    end
                    if(match_slot==VOICES-1)state<=14;else match_slot<=match_slot+1'b1;
                end
                14:begin
                    if(point[scan][20] && !used[scan])begin
                        if(best_slot<VOICES && live[best_slot] && missing[best_slot])begin
                            track[best_slot]<=scan;missing[best_slot]<=0;gap_age[best_slot]<=0;
                            last_point[best_slot]<=point[scan];used[scan]<=1;
                        end else if(free_slot<VOICES)begin
                            track[free_slot]<=scan;live[free_slot]<=1;missing[free_slot]<=0;gap_age[free_slot]<=0;
                            last_point[free_slot]<=point[scan];new_voice[free_slot]<=1;used[scan]<=1;
                        end
                    end
                    if(scan==9)begin slot<=0;state<=READ_POINT;end else begin scan<=scan+1'b1;state<=ALLOC;end
                end
                READ_POINT:begin
                    point_q<=missing[slot]?last_point[slot]:point[track[slot]];gain_q<=gain[track[slot]];state<=READ_POS;
                end
                READ_POS:state<=PITCH;
                PITCH:begin
                    if(live[slot] && new_voice[slot])begin
                        start_x[slot]<=x_pitch;
                        centre_x[slot]<={2'd0,semitone(x7[12:10]),7'd0};
                        centre_y[slot]<={row_note,7'd0};
                        before_x[slot]<=step_before(x7[12:10]);after_x[slot]<=step_after(x7[12:10]);
                        absolute_x[slot]<=0;
                        pitch_q<={onset_note,7'd0};filtered[slot]<=$signed({2'd0,onset_note,7'd0});
                        state<=OCTAVE;
                    end else if(live[slot])state<=15;
                    else state<=OCTAVE;
                end
                15:begin
                    a_coord<=x_pitch;
                    a_start<=start_x[slot];
                    a_centre<=centre_x[slot];
                    interval_before<={4'd0,before_x[slot]};
                    interval_after<={4'd0,after_x[slot]};state<=16;
                end
                16:begin
                    lower_bound<=$signed({2'd0,a_centre})-$signed({2'd0,interval_before});
                    upper_bound<=$signed({2'd0,a_centre})+$signed({2'd0,interval_after});
                    direction<=a_coord<a_start;
                    distance_q<=a_coord<a_start?a_start-a_coord:a_coord-a_start;state<=17;
                end
                17:begin
                    if(absolute_x[slot] ||
                        $signed({2'd0,a_coord})<=lower_bound || $signed({2'd0,a_coord})>=upper_bound)begin
                        axis_value<=a_coord;
                        absolute_x[slot]<=1;
                        state<=20;
                    end else begin
                        denominator<=direction?$signed({2'd0,a_start})-lower_bound:upper_bound-$signed({2'd0,a_start});
                        numerator<=(direction?interval_before:interval_after)==256?({11'd0,distance_q}<<8):({11'd0,distance_q}<<7);
                        remainder<=0;quotient<=0;divide_bit<=23;state<=18;
                    end
                end
                18:begin
                    numerator<={numerator[22:0],1'b0};
                    if(trial>=denominator)begin remainder<=trial-denominator;quotient<={quotient[22:0],1'b1};end
                    else begin remainder<=trial;quotient<={quotient[22:0],1'b0};end
                    if(divide_bit==0)state<=19;else divide_bit<=divide_bit-1'b1;
                end
                19:begin
                    axis_value <= axis_result<0 ? 13'd0 : axis_result>15'sd1408 ? 13'd1408 : axis_result[12:0];state<=20;
                end
                20:begin
                    desired_q<=$signed({2'd0,axis_value})+$signed({2'd0,centre_y[slot]});state<=12;
                end
                12:begin moving_q<=filtered_next;filtered[slot]<=filtered_next;state<=CLAMP_PITCH;end
                CLAMP_PITCH:begin
                    if(stepped) pitch_q<={rounded_pitch[12:7],7'd0};
                    else pitch_q<=clamped_pitch;
                    state<=OCTAVE;
                end
                OCTAVE:begin
                    if(pitch_q>=6144)begin octave_address<=pitch_q-6144;octave_shift<=4;end
                    else if(pitch_q>=4608)begin octave_address<=pitch_q-4608;octave_shift<=3;end
                    else if(pitch_q>=3072)begin octave_address<=pitch_q-3072;octave_shift<=2;end
                    else if(pitch_q>=1536)begin octave_address<=pitch_q-1536;octave_shift<=1;end
                    else begin octave_address<=pitch_q[10:0];octave_shift<=0;end
                    state<=READ_FCW;
                end
                READ_FCW:state<=STORE;
                STORE:begin
                    voice_points[slot*21+:21]<=point_q;
                    if(live[slot])chromatic_notes[slot*6+:6]<=pitch_q[12:7];
                    // Keep the last pitch on release so its envelope tail is not retuned.
                    if(live[slot])begin target[slot*32 +: 32]<=layout==1 ? ((octave_q>>1)<<octave_shift) : octave_q<<octave_shift;velocity[slot*8 +: 8]<=gain_q;note_index[slot]<=layout==1?white_index((pitch_q+13'd64)>>7):(pitch_q+13'd64)>>7;end
                    if(slot==VOICES-1)state<=PUBLISH;else begin slot<=slot+1'b1;state<=READ_POINT;end
                end
                PUBLISH:begin gate<=live & ~(ce?expired:{VOICES{1'b0}});done<=1;busy<=0;state<=IDLE;end
                default:begin gate<=0;live<=0;busy<=0;state<=IDLE;end
            endcase
        end
    end
endmodule
