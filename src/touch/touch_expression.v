// Four independent legato voices bound to stable IDs from the ten-track
// frontend. Targets update per voice; PUBLISH commits gates after all targets
// are ready. Crossing keys never retriggers the existing voices.
// Valid coordinates and per-track velocity are sampled on frontend.done.
module touch_expression(
    input clk,input rst,input enable,input ce,input update,
    input [209:0] points,input [79:0] track_velocity,
    output reg [3:0] gate,output reg [127:0] target,
    output reg [31:0] velocity,output reg busy,output reg done,
    output reg overrun
);
    localparam IDLE=0,KEEP=1,ALLOC=2,READ_POINT=3,READ_POS=4,
        PITCH=5,OCTAVE=6,READ_FCW=7,STORE=8,PUBLISH=9;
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
    reg [20:0] point_q;
    reg [7:0] gain_q;
    reg [10:0] position_rom[0:1023] /* synthesis syn_romstyle="block_rom" */;
    reg [31:0] octave_rom[0:2047] /* synthesis syn_romstyle="block_rom" */;
    reg [10:0] position_q,octave_address;
    reg [31:0] octave_q;
    reg [12:0] pitch_q;
    reg [1:0] octave_shift;
    initial begin
        $readmemh("rom/expression_position_v19.hex",position_rom);
        $readmemh("rom/expression_octave_v19.hex",octave_rom);
    end
    always @(posedge clk)begin
        position_q<=position_rom[point_q[19:10]];
        octave_q<=octave_rom[octave_address];
    end
    wire [12:0] x7={3'd0,point_q[19:10]}*7;
    function [3:0] semitone;
        input [2:0] col;
        begin case(col)
            0:semitone=0;1:semitone=2;2:semitone=4;3:semitone=5;
            4:semitone=7;5:semitone=9;default:semitone=11;
        endcase end
    endfunction
    wire [1:0] row=point_q[9:0]>=384 ? 2 : point_q[9:0]>=192 ? 1 : 0;
    wire [5:0] onset_note=row*6'd12+semitone(x7[12:10]);
    wire signed [14:0] moving_pitch=$signed({2'b00,anchor_pitch[slot]})
        +$signed({4'b0000,position_q})-$signed({4'b0000,anchor_position[slot]});
    wire [2:0] free_slot=!live[0] && reuse_ready[0] ? 0 :
        !live[1] && reuse_ready[1] ? 1 : !live[2] && reuse_ready[2] ? 2 :
        !live[3] && reuse_ready[3] ? 3 : 4;
    integer i;
    always @(posedge clk)begin
        if(rst || !enable)begin
            state<=IDLE;scan<=0;slot<=0;snapshot<=0;velocity_snapshot<=0;
            gate<=0;target<=0;velocity<={4{8'd128}};busy<=0;done<=0;overrun<=0;
            live<=0;new_voice<=0;reuse_ready<=4'hf;used<=0;
            point_q<=0;gain_q<=128;pitch_q<=0;octave_address<=0;octave_shift<=0;
            for(i=0;i<4;i=i+1)begin track[i]<=0;anchor_pitch[i]<=0;anchor_position[i]<=0;end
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
                            anchor_pitch[slot]<={onset_note,7'd0};anchor_position[slot]<=position_q;
                            pitch_q<={onset_note,7'd0};
                        end else pitch_q<=moving_pitch<0 ? 13'd0 : moving_pitch>4480 ? 13'd4480 : moving_pitch[12:0];
                    end
                    state<=OCTAVE;
                end
                OCTAVE:begin
                    if(pitch_q>=3072)begin octave_address<=pitch_q-3072;octave_shift<=2;end
                    else if(pitch_q>=1536)begin octave_address<=pitch_q-1536;octave_shift<=1;end
                    else begin octave_address<=pitch_q[10:0];octave_shift<=0;end
                    state<=READ_FCW;
                end
                READ_FCW:state<=STORE;
                STORE:begin
                    // Keep the last pitch on release so its envelope tail is not retuned.
                    if(live[slot])begin target[slot*32 +: 32]<=octave_q<<octave_shift;velocity[slot*8 +: 8]<=gain_q;end
                    if(slot==3)state<=PUBLISH;else begin slot<=slot+1'b1;state<=READ_POINT;end
                end
                PUBLISH:begin gate<=live;done<=1;busy<=0;state<=IDLE;end
                default:begin gate<=0;live<=0;busy<=0;state<=IDLE;end
            endcase
        end
    end
endmodule
