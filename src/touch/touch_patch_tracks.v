// Ten independent visual tracks, continuous coordinates and per-key ownership.
// Shared electrode charge is divided exactly in Q8 BEFORE centroid accumulation.
// Note indices are geometric C3..B3,C4..B4,C5..B5; no audio engine connection.
module touch_patch_tracks #(
    parameter TRACK_R=128,HYST=8,SNAPSHOT=1
)(
    input clk,input rst,input start,input [3:0] count,
    input [863:0] delta,input [1079:0] patches,
    output reg busy,output reg done,output reg error,
    output reg [209:0] points,output reg [159:0] strength,
    output reg [209:0] owners,output reg [20:0] notes,note_on,note_off,
    output reg [19:0] cycles
);
    `include "src/touch/touch_patch_tables.vh"
    localparam IDLE=0,INIT=1,CELL=2,SHARE=3,WALK=4,ACC=5,NEXT_CELL=6,
        CENTRE_INIT=7,CENTRE_DIV=8,CENTRE_STORE=9,MATCH_INIT=10,MATCH_RESET=11,
        MATCH_SCAN=12,MATCH_PICK=13,ALLOC_INIT=14,ALLOC=15,NOTES_INIT=16,NOTES=17,PUBLISH=18;
    reg [4:0] state;
    reg [3:0] count_q,slot,ci,best_ci,best_slot;
    reg [6:0] ch;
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
            if(j<count_q && patch_mask[j][ch])nowners=nowners+1'b1;
            if(!next_points[j*21+20] && free_slot==10)free_slot=j;
        end
    end
    wire [4:0] next_rem={share_r,share_q[15]};
    wire [20:0] nrx={rx,qx[31]},nry={ry,qy[31]};
    wire [20:0] xy=patch_xy(ch);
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
    wire [9:0] old_x=old_point[slot][19:10],old_y=old_point[slot][9:0];
    wire [9:0] dx=cx[ci]>old_x ? cx[ci]-old_x : old_x-cx[ci];
    wire [9:0] dy=cy[ci]>old_y ? cy[ci]-old_y : old_y-cy[ci];
    wire [10:0] distance={1'b0,dx}+{1'b0,dy};
    wire [9:0] nx=new_point[slot][19:10],ny=new_point[slot][9:0];
    wire [12:0] x7=nx*7;
    wire [12:0] lo=col[slot]*1024/7,hi=(col[slot]+13'd1)*1024/7;
    wire keep_x=tused[slot] && nx+HYST>=lo && nx<hi+HYST;
    wire keep_y=tused[slot] && ny+HYST>=row[slot]*192 && ny<(row[slot]+1)*192+HYST;
    wire [2:0] new_col=keep_x ? col[slot] : x7[12:10];
    wire [1:0] new_row=keep_y ? row[slot] : ny>=384 ? 2 : ny>=192 ? 1 : 0;
    wire [4:0] degree=new_row*7+new_col;
    integer i;
    always @(posedge clk)begin
        if(rst)begin
            state<=IDLE;busy<=0;done<=0;error<=0;points<=0;strength<=0;owners<=0;
            notes<=0;note_on<=0;note_off<=0;cycles<=0;count_q<=0;slot<=0;ci<=0;ch<=0;
            delta_snapshot<=0;patches_snapshot<=0;share_q<=0;allocated<=0;share_r<=0;owner_count<=0;
            bitno<=0;qx<=0;qy<=0;rx<=0;ry<=0;cused<=0;tused<=0;nearest<=0;best_ci<=0;best_slot<=10;
            next_points<=0;next_strength<=0;next_owners<=0;next_notes<=0;
            for(i=0;i<10;i=i+1)begin sx[i]<=0;sy[i]<=0;sw[i]<=0;cx[i]<=0;cy[i]<=0;col[i]<=0;row[i]<=0;end
        end else begin
            done<=0;note_on<=0;note_off<=0;
            if(busy)cycles<=cycles+1'b1;
            case(state)
                IDLE:if(start)begin
                    busy<=1;cycles<=0;error<=count>10;count_q<=count;
                    if(SNAPSHOT)begin delta_snapshot<=delta;patches_snapshot<=patches;end
                    next_points<=0;next_strength<=0;next_notes<=0;next_owners<=0;
                    slot<=0;ch<=0;state<=count>10 ? PUBLISH : INIT;
                end
                INIT:begin
                    sx[slot]<=0;sy[slot]<=0;sw[slot]<=0;
                    if(slot==9)begin slot<=0;state<=CELL;end else slot<=slot+1'b1;
                end
                CELL:begin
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
                    if(slot<count_q && patch_mask[slot][ch])begin
                        allocated<=share_q+(share_r!=0);
                        if(share_r!=0)share_r<=share_r-1'b1;
                        state<=ACC;
                    end else if(slot==9)state<=NEXT_CELL;else slot<=slot+1'b1;
                end
                ACC:begin
                    sx[slot]<=sx[slot]+wx;sy[slot]<=sy[slot]+wy;sw[slot]<=sw[slot]+allocated;
                    if(slot==9)state<=NEXT_CELL;else begin slot<=slot+1'b1;state<=WALK;end
                end
                NEXT_CELL:begin
                    if(ch==107)begin ci<=0;state<=CENTRE_INIT;end
                    else begin ch<=ch+1'b1;state<=CELL;end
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
                MATCH_RESET:begin ci<=0;slot<=0;nearest<=TRACK_R+1;best_slot<=10;state<=MATCH_SCAN;end
                MATCH_SCAN:begin
                    if(!cused[ci] && old_point[slot][20] && !tused[slot] && distance<nearest)begin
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
                            end
                        end
                    end
                    if(ci+1==count_q)state<=NOTES_INIT;else ci<=ci+1'b1;
                end
                NOTES_INIT:begin slot<=0;next_owners<=0;next_notes<=0;state<=NOTES;end
                NOTES:begin
                    if(new_point[slot][20])begin
                        col[slot]<=new_col;row[slot]<=new_row;
                        next_notes[degree]<=1;next_owners[degree*10+slot]<=1;
                    end
                    if(slot==9)state<=PUBLISH;else slot<=slot+1'b1;
                end
                PUBLISH:begin
                    points<=error ? 210'd0 : next_points;strength<=error ? 160'd0 : next_strength;
                    owners<=error ? 210'd0 : next_owners;notes<=error ? 21'd0 : next_notes;
                    note_on<=error ? 21'd0 : next_notes&~notes;
                    note_off<=error ? notes : notes&~next_notes;
                    busy<=0;done<=1;state<=IDLE;
                end
                default:begin error<=1;state<=PUBLISH;end
            endcase
        end
    end
endmodule
