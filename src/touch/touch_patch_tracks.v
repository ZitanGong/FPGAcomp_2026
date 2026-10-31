// Ten independent visual tracks, continuous coordinates and per-key ownership.
// Shared electrode charge is divided exactly in Q8 BEFORE centroid accumulation.
// Note indices are geometric C3..B3,C4..B4,C5..B5; no audio engine connection.
module touch_patch_tracks #(
    parameter TRACK_R=128,HYST=8,SNAPSHOT=1,PIPELINED=0,VELOCITY_EN=0,FILM=0
)(
    input clk,input rst,input start,input [3:0] count,
    input [863:0] delta,input [1079:0] patches,
    output reg busy,output reg done,output reg error,
    output reg [209:0] points,output reg [159:0] strength,
    output reg [209:0] owners,output reg [20:0] notes,note_on,note_off,
    output reg [19:0] cycles,
    output reg [167:0] velocity,
    output [79:0] track_velocity_all
);
    `include "src/touch/touch_patch_tables.vh"
    localparam IDLE=0,INIT=1,CELL=2,SHARE=3,WALK=4,ACC=5,NEXT_CELL=6,
        CENTRE_INIT=7,CENTRE_DIV=8,CENTRE_STORE=9,MATCH_INIT=10,MATCH_RESET=11,
        MATCH_SCAN=12,MATCH_PICK=13,ALLOC_INIT=14,ALLOC=15,NOTES_INIT=16,NOTES=17,PUBLISH=18,
        MULT=19,NOTE_BIN=20,NOTE_WRITE=21;
    reg [4:0] state;
    reg [3:0] count_q,slot,ci,best_ci,best_slot;
    reg [6:0] ch;
    reg [9:0] cell_owners_q;
    reg [863:0] delta_snapshot;
    reg [1079:0] patches_snapshot;
    wire [863:0] delta_q=SNAPSHOT ? delta_snapshot : delta;
    wire [1079:0] patches_q=SNAPSHOT ? patches_snapshot : patches;
    // Index whole records, then fixed fields. A variable bit offset such as
    // slot*21+10 builds a wide barrel selector in Gowin instead of a ten-way
    // record mux. These are wiring aliases, with no extra storage or latency.
    wire [20:0] old_point[0:9],new_point[0:9];
    wire [107:0] patch_mask[0:9];
    wire [7:0] delta_cell[0:107];
    reg [209:0] next_points,next_owners;
    genvar g;
    generate for(g=0;g<10;g=g+1)begin: point_records
        assign old_point[g]=points[g*21 +: 21];
        assign new_point[g]=next_points[g*21 +: 21];
        assign patch_mask[g]=patches_q[g*108 +: 108];
    end
    for(g=0;g<108;g=g+1)begin: input_records
        assign delta_cell[g]=delta_q[g*8 +: 8];
    end endgenerate
    reg [31:0] sx[0:9],sy[0:9];
    reg [19:0] sw[0:9];
    reg [9:0] cx[0:9],cy[0:9];
    reg [2:0] col[0:9];reg [1:0] row[0:9];
    reg [9:0] cused,tused;
    reg [10:0] nearest;
    reg [159:0] next_strength;
    // Relative touch intensity uses the strongest ALLOCATED electrode, not
    // total charge: spanning four electrodes must not make a light touch loud.
    // Shared charge is split by the unchanged Q8 ownership calculation first.
    reg [79:0] peak_levels,track_velocities;
    // Valid together with done/points; read before the next transaction starts.
    assign track_velocity_all=VELOCITY_EN ? track_velocities : {10{8'd128}};
    wire [7:0] peak_level[0:9],track_velocity[0:9];
    genvar vi;
    generate for(vi=0;vi<10;vi=vi+1)begin: velocity_records
        assign peak_level[vi]=peak_levels[vi*8 +: 8];
        assign track_velocity[vi]=track_velocities[vi*8 +: 8];
    end endgenerate
    reg [167:0] next_velocity;
    wire [7:0] slot_velocity=track_velocity[slot];
    function [7:0] touch_gain;
        input [7:0] peak;
        reg [7:0] distance;
        reg [9:0] scaled;
        begin
            distance=peak-(FILM?8'd8:8'd16);
            scaled={2'b00,distance}+{1'b0,distance,1'b0};
            // 32/128 floor keeps recognized soft notes audible; 128 is unity.
            // 16..80 maps monotonically to 32..128, without a multiplier.
            // 0.05 mm film starting profile: 8..40 -> 32..128. Retain
            // onset-only gain and unity ceiling; never amplify above unity.
            touch_gain=FILM ? (peak<=8?8'd32:peak>=40?8'd128:8'd32+scaled[7:0]) :
                (peak<=16 ? 8'd32 : peak>=80 ? 8'd128 : 8'd32+scaled[8:1]);
        end
    endfunction
    wire [3:0] gain_index=state==MATCH_PICK ? best_ci : ci;
    wire [7:0] candidate_gain=touch_gain(peak_level[gain_index]);
    reg [20:0] next_notes;
    reg [15:0] share_q,allocated;
    reg [3:0] share_r,owner_count;
    reg [5:0] bitno;
    reg [31:0] qx,qy;
    reg [19:0] rx,ry;
    reg [3:0] nowners,free_slot;
    integer j;
    always @*begin
        nowners=0;free_slot=10;
        for(j=0;j<10;j=j+1)begin
            if(j<count_q && cell_owners_q[j])nowners=nowners+1'b1;
            if(!next_points[j*21+20] && free_slot==10)free_slot=j;
        end
    end
    wire [4:0] next_rem={share_r,share_q[15]};
    wire [20:0] nrx={rx,qx[31]},nry={ry,qy[31]};
    // Keep a real register after combinational geometry. Otherwise Gowin
    // infers a width-reduced pROM whose packed INIT differs in gate replay.
    (* syn_preserve=1 *) reg [20:0] xy_q;
    (* syn_dspstyle="dsp",syn_preserve=1 *) reg signed [27:0] wx_q,wy_q;
    wire [20:0] xy=PIPELINED ? xy_q : patch_xy(ch);
    function [17:0] mul810;
        input [7:0] w;input [9:0] x;
        reg [17:0] p0,p1,p2,p3;
        begin
            p0=(w[0]?{8'd0,x}:18'd0)+(w[1]?{7'd0,x,1'b0}:18'd0);
            p1=(w[2]?{6'd0,x,2'd0}:18'd0)+(w[3]?{5'd0,x,3'd0}:18'd0);
            p2=(w[4]?{4'd0,x,4'd0}:18'd0)+(w[5]?{3'd0,x,5'd0}:18'd0);
            p3=(w[6]?{2'd0,x,6'd0}:18'd0)+(w[7]?{1'd0,x,7'd0}:18'd0);
            mul810=(p0+p1)+(p2+p3);
        end
    endfunction
    wire [25:0] wx={8'd0,mul810(allocated[7:0],xy[19:10])}+{mul810(allocated[15:8],xy[19:10]),8'd0};
    wire [25:0] wy={8'd0,mul810(allocated[7:0],xy[9:0])}+{mul810(allocated[15:8],xy[9:0]),8'd0};
    reg [20:0] match_point_q;
    wire [20:0] match_point=PIPELINED ? match_point_q : old_point[slot];
    wire [9:0] old_x=match_point[19:10],old_y=match_point[9:0];
    wire [9:0] dx=cx[ci]>old_x ? cx[ci]-old_x : old_x-cx[ci];
    wire [9:0] dy=cy[ci]>old_y ? cy[ci]-old_y : old_y-cy[ci];
    wire [10:0] distance={1'b0,dx}+{1'b0,dy};
    wire [9:0] nx=new_point[slot][19:10],ny=new_point[slot][9:0];
    reg [9:0] key_x_q,key_y_q;
    reg [2:0] key_col_q,note_col_q;
    reg [1:0] key_row_q,note_row_q;
    reg key_used_q,note_valid_q;
    wire [9:0] key_x=PIPELINED ? key_x_q : nx,key_y=PIPELINED ? key_y_q : ny;
    wire [2:0] key_col=PIPELINED ? key_col_q : col[slot];
    wire [1:0] key_row=PIPELINED ? key_row_q : row[slot];
    wire key_used=PIPELINED ? key_used_q : tused[slot];
    // Exact floor(k*1024/7) for every possible 3-bit column and k+1.
    function [12:0] key_boundary;
        input [3:0] k;
        begin case(k)
            0:key_boundary=0;1:key_boundary=146;2:key_boundary=292;
            3:key_boundary=438;4:key_boundary=585;5:key_boundary=731;
            6:key_boundary=877;7:key_boundary=1024;8:key_boundary=1170;
            default:key_boundary=0;
        endcase end
    endfunction
    wire [12:0] x7=key_x*7;
    wire [12:0] lo=PIPELINED ? key_boundary({1'b0,key_col}) : col[slot]*1024/7;
    wire [12:0] hi=PIPELINED ? key_boundary({1'b0,key_col}+4'd1) : (col[slot]+13'd1)*1024/7;
    wire keep_x=key_used && key_x+HYST>=lo && key_x<hi+HYST;
    wire keep_y=key_used && key_y+HYST>=key_row*192 && key_y<(key_row+1)*192+HYST;
    wire [2:0] new_col=keep_x ? key_col : x7[12:10];
    wire [1:0] new_row=keep_y ? key_row : key_y>=384 ? 2 : key_y>=192 ? 1 : 0;
    wire [4:0] degree=new_row*7+new_col;
    wire [4:0] note_degree=note_row_q*7+note_col_q;
    integer i;
    always @(posedge clk)begin
        if(rst)begin
            state<=IDLE;busy<=0;done<=0;error<=0;points<=0;strength<=0;owners<=0;
            notes<=0;note_on<=0;note_off<=0;cycles<=0;count_q<=0;slot<=0;ci<=0;ch<=0;cell_owners_q<=0;
            delta_snapshot<=0;patches_snapshot<=0;share_q<=0;allocated<=0;share_r<=0;owner_count<=0;
            bitno<=0;qx<=0;qy<=0;rx<=0;ry<=0;cused<=0;tused<=0;nearest<=0;best_ci<=0;best_slot<=10;
            next_points<=0;next_strength<=0;next_owners<=0;next_notes<=0;
            velocity<={21{8'd128}};next_velocity<=0;peak_levels<=0;track_velocities<=0;
            match_point_q<=0;xy_q<=0;wx_q<=0;wy_q<=0;key_x_q<=0;key_y_q<=0;
            key_col_q<=0;key_row_q<=0;note_col_q<=0;note_row_q<=0;key_used_q<=0;note_valid_q<=0;
            for(i=0;i<10;i=i+1)begin sx[i]<=0;sy[i]<=0;sw[i]<=0;cx[i]<=0;cy[i]<=0;col[i]<=0;row[i]<=0;end
        end else begin
            done<=0;note_on<=0;note_off<=0;
            if(busy)cycles<=cycles+1'b1;
            case(state)
                IDLE:if(start)begin
                    busy<=1;cycles<=0;error<=count>10;count_q<=count;
                    if(SNAPSHOT)begin delta_snapshot<=delta;patches_snapshot<=patches;end
                    next_points<=0;next_strength<=0;next_notes<=0;next_owners<=0;
                    if(VELOCITY_EN)next_velocity<=0;
                    slot<=0;ch<=0;state<=count>10 ? PUBLISH : INIT;
                end
                INIT:begin
                    sx[slot]<=0;sy[slot]<=0;sw[slot]<=0;
                    if(VELOCITY_EN)for(i=0;i<10;i=i+1)if(slot==i)peak_levels[i*8 +: 8]<=0;
                    if(slot==9)begin
                        for(i=0;i<10;i=i+1)cell_owners_q[i]<=patch_mask[i][0];
                        slot<=0;state<=CELL;
                    end else slot<=slot+1'b1;
                end
                CELL:begin
                    if(PIPELINED)xy_q<=patch_xy(ch);
                    if(nowners==0)state<=NEXT_CELL;
                    else begin
                        owner_count<=nowners;share_q<={delta_cell[ch],8'd0};share_r<=0;
                        bitno<=15;state<=SHARE;
                    end
                end
                SHARE:begin
                    share_q<={share_q[14:0],next_rem>=owner_count};
                    share_r<=next_rem>=owner_count ? next_rem-owner_count : next_rem;
                    if(bitno==0)begin slot<=0;state<=WALK;end else bitno<=bitno-1'b1;
                end
                WALK:begin
                    if(slot<count_q && cell_owners_q[slot])begin
                        allocated<=share_q+(share_r!=0);
                        if(share_r!=0)share_r<=share_r-1'b1;
                        state<=PIPELINED ? MULT : ACC;
                    end else if(slot==9)state<=NEXT_CELL;else slot<=slot+1'b1;
                end
                MULT:begin
                    wx_q<=$signed({1'b0,allocated})*$signed({1'b0,xy[19:10]});
                    wy_q<=$signed({1'b0,allocated})*$signed({1'b0,xy[9:0]});
                    state<=ACC;
                end
                ACC:begin
                    sx[slot]<=sx[slot]+(PIPELINED ? wx_q[25:0] : wx);
                    sy[slot]<=sy[slot]+(PIPELINED ? wy_q[25:0] : wy);sw[slot]<=sw[slot]+allocated;
                    if(VELOCITY_EN)for(i=0;i<10;i=i+1)if(slot==i && allocated[15:8]>peak_level[i])peak_levels[i*8 +: 8]<=allocated[15:8];
                    if(slot==9)state<=NEXT_CELL;else begin slot<=slot+1'b1;state<=WALK;end
                end
                NEXT_CELL:begin
                    if(ch==107)begin ci<=0;state<=CENTRE_INIT;end
                    else begin
                        for(i=0;i<10;i=i+1)cell_owners_q[i]<=patch_mask[i][ch+7'd1];
                        ch<=ch+1'b1;state<=CELL;
                    end
                end
                CENTRE_INIT:begin
                    if(ci==count_q)state<=MATCH_INIT;
                    else if(sw[ci]==0)begin error<=1;state<=PUBLISH;end
                    else begin qx<=sx[ci];qy<=sy[ci];rx<=0;ry<=0;bitno<=31;state<=CENTRE_DIV;end
                end
                CENTRE_DIV:begin
                    rx<=nrx>=sw[ci] ? nrx-sw[ci] : nrx;qx<={qx[30:0],nrx>=sw[ci]};
                    ry<=nry>=sw[ci] ? nry-sw[ci] : nry;qy<={qy[30:0],nry>=sw[ci]};
                    if(bitno==0)state<=CENTRE_STORE;else bitno<=bitno-1'b1;
                end
                CENTRE_STORE:begin cx[ci]<=qx[9:0];cy[ci]<=qy[9:0];ci<=ci+1'b1;state<=CENTRE_INIT;end
                MATCH_INIT:begin cused<=0;tused<=0;state<=count_q==0 ? NOTES_INIT : MATCH_RESET;end
                MATCH_RESET:begin ci<=0;slot<=0;nearest<=TRACK_R+1;best_slot<=10;if(PIPELINED)match_point_q<=old_point[0];state<=MATCH_SCAN;end
                MATCH_SCAN:begin
                    if(PIPELINED)match_point_q<=old_point[slot==9 ? 4'd0 : slot+4'd1];
                    if(!cused[ci] && match_point[20] && !tused[slot] && distance<nearest)begin
                        nearest<=distance;best_ci<=ci;best_slot<=slot;
                    end
                    if(slot==9)begin
                        slot<=0;if(ci+1==count_q)state<=MATCH_PICK;else ci<=ci+1'b1;
                    end else slot<=slot+1'b1;
                end
                MATCH_PICK:begin
                    if(best_slot==10)state<=ALLOC_INIT;
                    else begin
                        for(i=0;i<10;i=i+1)if(best_slot==i)begin
                            next_points[i*21 +: 21]<={1'b1,cx[best_ci],cy[best_ci]};
                            next_strength[i*16 +: 16]<={4'd0,sw[best_ci][19:8]};
                            if(VELOCITY_EN)track_velocities[i*8 +: 8]<=candidate_gain;
                        end
                        cused[best_ci]<=1;tused[best_slot]<=1;state<=MATCH_RESET;
                    end
                end
                ALLOC_INIT:begin ci<=0;state<=ALLOC;end
                ALLOC:begin
                    if(!cused[ci])begin
                        if(free_slot==10)begin error<=1;state<=PUBLISH;end
                        else begin
                            for(i=0;i<10;i=i+1)if(free_slot==i)begin
                                next_points[i*21 +: 21]<={1'b1,cx[ci],cy[ci]};
                                next_strength[i*16 +: 16]<={4'd0,sw[ci][19:8]};
                                if(VELOCITY_EN)track_velocities[i*8 +: 8]<=candidate_gain;
                            end
                        end
                    end
                    if(ci+1==count_q)state<=NOTES_INIT;else ci<=ci+1'b1;
                end
                NOTES_INIT:begin slot<=0;next_owners<=0;next_notes<=0;state<=NOTES;end
                NOTES:begin
                    if(PIPELINED)begin
                        key_x_q<=nx;key_y_q<=ny;key_col_q<=col[slot];key_row_q<=row[slot];
                        key_used_q<=tused[slot];note_valid_q<=new_point[slot][20];state<=NOTE_BIN;
                    end else begin
                    if(new_point[slot][20])begin
                        col[slot]<=new_col;row[slot]<=new_row;
                        next_notes[degree]<=1;next_owners[degree*10+slot]<=1;
                        if(VELOCITY_EN)for(i=0;i<21;i=i+1)
                            if(degree==i && slot_velocity>next_velocity[i*8 +: 8])next_velocity[i*8 +: 8]<=slot_velocity;
                    end
                    if(slot==9)state<=PUBLISH;else slot<=slot+1'b1;
                    end
                end
                NOTE_BIN:begin
                    note_col_q<=new_col;note_row_q<=new_row;
                    state<=NOTE_WRITE;
                end
                NOTE_WRITE:begin
                    if(note_valid_q)begin
                        col[slot]<=note_col_q;row[slot]<=note_row_q;
                        for(i=0;i<21;i=i+1)if(note_degree==i)next_notes[i]<=1;
                        if(VELOCITY_EN)for(i=0;i<21;i=i+1)
                            if(note_degree==i && slot_velocity>next_velocity[i*8 +: 8])next_velocity[i*8 +: 8]<=slot_velocity;
                        next_owners[note_degree*10+slot]<=1;
                    end
                    if(slot==9)state<=PUBLISH;else begin slot<=slot+1'b1;state<=NOTES;end
                end
                PUBLISH:begin
                    points<=error ? 210'd0 : next_points;strength<=error ? 160'd0 : next_strength;
                    owners<=error ? 210'd0 : next_owners;notes<=error ? 21'd0 : next_notes;
                    velocity<=VELOCITY_EN ? (error ? 168'd0 : next_velocity) : {21{8'd128}};
                    note_on<=error ? 21'd0 : next_notes&~notes;
                    note_off<=error ? notes : notes&~next_notes;
                    busy<=0;done<=1;state<=IDLE;
                end
                default:begin error<=1;state<=PUBLISH;end
            endcase
        end
    end
endmodule
