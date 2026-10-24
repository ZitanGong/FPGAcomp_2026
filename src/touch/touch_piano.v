module touch_piano #(
    parameter CLK_HZ=52500000, ON_TH=12, OFF_TH=7,
    parameter NOISE=4, RADIUS=125, TRACK_R=220, HYST=8, STALE_MS=20,
    parameter XY_SHIFT=2, XY_DEAD=2, XY_FAST=32,
    parameter XY_LOCK=12, XY_CONFIRM=3, XY_STILL=6, XY_STILL_DEAD=2,
    parameter XY_WEAK=32, XY_WEAK_SUM=40
)(
    input clk, input rst, input enable,
    input [863:0] delta, input [107:0] oor,
    input [8:0] ready, input [8:0] fault, input [8:0] fresh,
    output reg [20:0] gate, output reg [167:0] velocity,
    output reg [107:0] selected, output reg update,
    output reg [83:0] points, output reg [127:0] target,
    output reg [20:0] note_mask,
    output [83:0] debug_raw_points
);
    // BEGIN GENERATED GEOMETRY: tools/gen_touch_piano_map.py
    // Explicit constants avoid the v13 dual-read ROM initialization mismatch.
    function [20:0] geometry;
        input [6:0] channel;
        begin case(channel)
            7'd0:geometry=21'h12ae2e;
            7'd1:geometry=21'h14722e;
            7'd2:geometry=21'h139206;
            7'd3:geometry=21'h1471cc;
            7'd4:geometry=21'h138d93;
            7'd5:geometry=21'h12adcc;
            7'd6:geometry=21'h11c993;
            7'd7:geometry=21'h10e5cc;
            7'd8:geometry=21'h11ca06;
            7'd9:geometry=21'h104593;
            7'd10:geometry=21'h104a05;
            7'd11:geometry=21'h10e62e;
            7'd12:geometry=21'h10e15a;
            7'd13:geometry=21'h104520;
            7'd14:geometry=21'h12a95a;
            7'd15:geometry=21'h138d20;
            7'd16:geometry=21'h146d5a;
            7'd17:geometry=21'h155520;
            7'd18:geometry=21'h1470e6;
            7'd19:geometry=21'h138cad;
            7'd20:geometry=21'h12ace6;
            7'd21:geometry=21'h11c8ad;
            7'd22:geometry=21'h10e4e6;
            7'd23:geometry=21'h11c920;
            7'd24:geometry=21'h147073;
            7'd25:geometry=21'h1554ad;
            7'd26:geometry=21'h155439;
            7'd27:geometry=21'h147011;
            7'd28:geometry=21'h138c39;
            7'd29:geometry=21'h12ac73;
            7'd30:geometry=21'h12a811;
            7'd31:geometry=21'h11c839;
            7'd32:geometry=21'h10e411;
            7'd33:geometry=21'h104439;
            7'd34:geometry=21'h1044ad;
            7'd35:geometry=21'h10e473;
            7'd36:geometry=21'h17fe2e;
            7'd37:geometry=21'h19c22e;
            7'd38:geometry=21'h18e206;
            7'd39:geometry=21'h19c5cc;
            7'd40:geometry=21'h18e193;
            7'd41:geometry=21'h1801cc;
            7'd42:geometry=21'h171d93;
            7'd43:geometry=21'h155593;
            7'd44:geometry=21'h1639cc;
            7'd45:geometry=21'h171a06;
            7'd46:geometry=21'h155606;
            7'd47:geometry=21'h163a2e;
            7'd48:geometry=21'h17fd5a;
            7'd49:geometry=21'h19c55a;
            7'd50:geometry=21'h1aa920;
            7'd51:geometry=21'h18e120;
            7'd52:geometry=21'h19c4e6;
            7'd53:geometry=21'h18e0ad;
            7'd54:geometry=21'h180073;
            7'd55:geometry=21'h1800e6;
            7'd56:geometry=21'h171cad;
            7'd57:geometry=21'h171d20;
            7'd58:geometry=21'h1638e6;
            7'd59:geometry=21'h16355a;
            7'd60:geometry=21'h163811;
            7'd61:geometry=21'h171c39;
            7'd62:geometry=21'h163873;
            7'd63:geometry=21'h000000;
            7'd64:geometry=21'h000000;
            7'd65:geometry=21'h000000;
            7'd66:geometry=21'h000000;
            7'd67:geometry=21'h1aa839;
            7'd68:geometry=21'h19c473;
            7'd69:geometry=21'h19c411;
            7'd70:geometry=21'h18e039;
            7'd71:geometry=21'h180011;
            7'd72:geometry=21'h1d4e2e;
            7'd73:geometry=21'h1f122e;
            7'd74:geometry=21'h1fb206;
            7'd75:geometry=21'h1e3205;
            7'd76:geometry=21'h1f19cc;
            7'd77:geometry=21'h1fb993;
            7'd78:geometry=21'h1d51cc;
            7'd79:geometry=21'h1b8dcc;
            7'd80:geometry=21'h1c6a06;
            7'd81:geometry=21'h1aa993;
            7'd82:geometry=21'h1aa606;
            7'd83:geometry=21'h1b8a2e;
            7'd84:geometry=21'h1d515a;
            7'd85:geometry=21'h1e3593;
            7'd86:geometry=21'h1f195a;
            7'd87:geometry=21'h1e3520;
            7'd88:geometry=21'h1f18e6;
            7'd89:geometry=21'h1fb920;
            7'd90:geometry=21'h1fb8ad;
            7'd91:geometry=21'h1d50e6;
            7'd92:geometry=21'h1c7120;
            7'd93:geometry=21'h1b8ce6;
            7'd94:geometry=21'h1b8d5a;
            7'd95:geometry=21'h1c7193;
            7'd96:geometry=21'h1d5073;
            7'd97:geometry=21'h1e34ad;
            7'd98:geometry=21'h1f1873;
            7'd99:geometry=21'h1fb839;
            7'd100:geometry=21'h1f1811;
            7'd101:geometry=21'h1e3439;
            7'd102:geometry=21'h1d5411;
            7'd103:geometry=21'h1c7039;
            7'd104:geometry=21'h1b8c11;
            7'd105:geometry=21'h1aa8ad;
            7'd106:geometry=21'h1b8c73;
            7'd107:geometry=21'h1c70ad;
            default:geometry=0;
        endcase end
    endfunction
    // END GENERATED GEOMETRY
    localparam IDLE=0, PREP=1, SEARCH=2, PICK=3, SUM=4,
               DIV_INIT=5, DIVIDE=6, MATCH=7, ZONE=9, STORE=10, PUBLISH=11,
               FILTER=12, POP=13, ABS=14, STEP=15, APPLY=16, LOCK=17,
               BFS_NEXT=18, COMP_STORE=19, MATCH_INIT=20, MATCH_RESET=21,
               MATCH_PICK=22, ALLOC=23, LOAD=24;
    reg [4:0] state;
    reg [31:0] tick;
    reg [7:0] age [0:8];
    wire ms_tick=tick==CLK_HZ/1000-1;
    wire [107:0] healthy;
    reg [863:0] data_q;
    reg [107:0] good_q, chosen;
    reg [7:0] level [0:107];

    reg [31:0] scale [0:20];
    reg [6:0] idx;
    reg [7:0] peak;
    reg [6:0] seed,queue[0:107],head,tail;
    reg [9:0] px,py,cx,cy;
    reg [9:0] hx,hy,raw_x,raw_y;
    reg [2:0] count,mi,slot,ci,best_c;
    reg [3:0] used,bound,cont;
    reg [9:0] ux[0:3],uy[0:3];
    reg [7:0] strength[0:3];
    reg [15:0] weight[0:3];
    reg [2:0] link[0:3];
    reg [9:0] tx [0:3],ty [0:3];
    (* syn_preserve=1 *) reg [13:0] fx [0:3],fy [0:3];
    (* syn_preserve=1 *) reg signed [14:0] dfx,dfy,stepx,stepy;
    (* syn_preserve=1 *) reg [14:0] magx,magy;
    reg [9:0] lx [0:3],ly [0:3],mx [0:3],my [0:3];
    reg [9:0] lim [0:3];
    reg [7:0] run [0:3],still [0:3];
    reg [3:0] moving;
    wire [83:0] raw_points /* synthesis syn_keep=1 */;
    assign debug_raw_points=raw_points;
    reg [2:0] col [0:3],new_col;
    reg [1:0] row [0:3],new_row;
    reg [3:0] next_gate;
    reg [83:0] next_points;
    reg [127:0] next_target;
    reg [167:0] next_vel;
    reg [20:0] next_notes;
    reg [10:0] nearest;
    reg [2:0] match_id;
    reg [25:0] sx,sy,qx,qy;
    reg [15:0] sw;
    reg [16:0] rx,ry;
    reg [4:0] bitno;
    wire [20:0] meta=geometry(idx);
    wire [20:0] qmeta=geometry(queue[head]);
    wire [9:0] ex=meta[19:10],ey=meta[9:0];
    wire [9:0] dx=ex>hx ? ex-hx : hx-ex;
    wire [9:0] dy=ey>hy ? ey-hy : hy-ey;
    wire [10:0] sep={1'b0,dx}+{1'b0,dy};
    wire [7:0] w=level[idx]>NOISE ? level[idx] : 8'd0;
    // Exact unsigned product. Keep this explicit shift/add tree: Gowin
    // v1.9.12.03 fused sx + w*ex into a multiply with lost accumulation
    // in the v13 mapper. Gate-level replay covers this workaround.
    function [17:0] mul810;
        input [7:0] weight; input [9:0] coord;
        reg [17:0] p0,p1,p2,p3;
        begin
            p0=(weight[0]?{8'd0,coord}:18'd0)+(weight[1]?{7'd0,coord,1'b0}:18'd0);
            p1=(weight[2]?{6'd0,coord,2'd0}:18'd0)+(weight[3]?{5'd0,coord,3'd0}:18'd0);
            p2=(weight[4]?{4'd0,coord,4'd0}:18'd0)+(weight[5]?{3'd0,coord,5'd0}:18'd0);
            p3=(weight[6]?{2'd0,coord,6'd0}:18'd0)+(weight[7]?{1'd0,coord,7'd0}:18'd0);
            mul810=(p0+p1)+(p2+p3);
        end
    endfunction
    wire [17:0] wx=mul810(w,ex),wy=mul810(w,ey);
    wire [17:0] nx={rx,qx[25]},ny={ry,qy[25]};
    wire [12:0] x7=cx*7;
    wire [12:0] old_lo=col[slot[1:0]]*1024/7;
    wire [12:0] old_hi=(col[slot[1:0]]+13'd1)*1024/7;
    wire [10:0] old_bot=row[slot[1:0]]*192;
    wire [10:0] old_top=(row[slot[1:0]]+11'd1)*192;
    wire keep_x=gate[slot] && cx+HYST>=old_lo && cx<old_hi+HYST;
    wire keep_y=gate[slot] && cy+HYST>=old_bot && cy<old_top+HYST;
    wire [4:0] degree=new_row*7+new_col;
    integer i;
    initial begin $readmemh("rom/touch_scale.hex",scale); end
    function [4:0] key_index;
        input [4:0] d;
        begin
            case(d)
                0:key_index=4;1:key_index=5;2:key_index=6;3:key_index=0;
                4:key_index=1;5:key_index=2;6:key_index=3;7:key_index=11;
                8:key_index=12;9:key_index=13;10:key_index=7;11:key_index=8;
                12:key_index=9;13:key_index=10;14:key_index=18;15:key_index=19;
                16:key_index=20;17:key_index=14;18:key_index=15;19:key_index=16;
                default:key_index=17;
            endcase
        end
    endfunction
    function [7:0] gain;
        input [7:0] v;
        begin gain=v>=ON_TH+48 ? 128 : v<=ON_TH ? 32 : 32+2*(v-ON_TH); end
    endfunction
    function [10:0] distance;
        input [9:0] ax,ay,bx,by;
        reg [9:0] ux,uy;
        begin ux=ax>bx ? ax-bx : bx-ax;uy=ay>by ? ay-by : by-ay;distance={1'b0,ux}+{1'b0,uy};end
    endfunction
    wire signed [14:0] stepx_n=magx>=XY_FAST*16 ? $signed(magx>>1) : $signed(magx>>XY_SHIFT);
    wire signed [14:0] stepy_n=magy>=XY_FAST*16 ? $signed(magy>>1) : $signed(magy>>XY_SHIFT);
    wire [9:0] out_x=(fx[slot[1:0]]+14'd8)>>4,out_y=(fy[slot[1:0]]+14'd8)>>4;
    wire [9:0] lock_dx=out_x>lx[slot] ? out_x-lx[slot] : lx[slot]-out_x;
    wire [9:0] lock_dy=out_y>ly[slot] ? out_y-ly[slot] : ly[slot]-out_y;
    wire [9:0] quiet_dx=out_x>mx[slot] ? out_x-mx[slot] : mx[slot]-out_x;
    wire [9:0] quiet_dy=out_y>my[slot] ? out_y-my[slot] : my[slot]-out_y;
    wire [9:0] lock_size=sw<XY_WEAK_SUM && XY_WEAK>XY_LOCK ? XY_WEAK : XY_LOCK;
    wire [9:0] lock_now=lim[slot]>lock_size ? lim[slot] : lock_size;
    wire held=match_id<4;
    wire far_move=lock_dx>lock_now || lock_dy>lock_now;
    wire quiet=quiet_dx<=XY_STILL_DEAD && quiet_dy<=XY_STILL_DEAD;
    genvar g;
    generate for(g=0;g<108;g=g+1) begin: HEALTH
        assign healthy[g]=ready[g/12] && !fault[g/12] && age[g/12]<STALE_MS && !oor[g];
    end endgenerate
    generate for(g=0;g<4;g=g+1) begin: RAW
        assign raw_points[g*21 +: 21]=gate[g] ? {1'b1,tx[g],ty[g]} : 21'd0;
    end endgenerate
    always @(posedge clk) begin
        if(rst) begin tick<=0; for(i=0;i<9;i=i+1) age[i]<=STALE_MS; end
        else begin
            tick<=ms_tick ? 0 : tick+1'b1;
            for(i=0;i<9;i=i+1) begin
                if(fresh[i]) age[i]<=0;
                else if(ms_tick && age[i]<STALE_MS) age[i]<=age[i]+1'b1;
            end
        end
    end
    always @(posedge clk) begin
        if(rst || !enable) begin
            state<=IDLE; gate<=0; velocity<={21{8'd128}}; selected<=0;
            update<=0; points<=0; target<=0; note_mask<=0;
            idx<=0; peak<=0; px<=0; py<=0; cx<=0; cy<=0;
            hx<=0;hy<=0;raw_x<=0;raw_y<=0;
            dfx<=0;dfy<=0;magx<=0;magy<=0;stepx<=0;stepy<=0;
            count<=0; mi<=0; slot<=0; ci<=0;best_c<=4;
            used<=0;bound<=0;cont<=0;nearest<=0;match_id<=4;moving<=0;
            seed<=0;head<=0;tail<=0;
            sx<=0;sy<=0;sw<=0;qx<=0;qy<=0;rx<=0;ry<=0;bitno<=0;
            data_q<=0;good_q<=0;chosen<=0;next_gate<=0;next_points<=0;
            next_target<=0;next_vel<={21{8'd128}};next_notes<=0;new_col<=0;new_row<=0;
            for(i=0;i<4;i=i+1) begin
                tx[i]<=0;ty[i]<=0;fx[i]<=0;fy[i]<=0;col[i]<=0;row[i]<=0;
                lx[i]<=0;ly[i]<=0;mx[i]<=0;my[i]<=0;run[i]<=0;still[i]<=0;lim[i]<=XY_LOCK;
                ux[i]<=0;uy[i]<=0;strength[i]<=0;weight[i]<=0;link[i]<=4;
            end
        end else begin
            update<=0;
            case(state)
                IDLE: if(ms_tick) begin
                    data_q<=delta;good_q<=healthy;chosen<=0;used<=0;
                    next_gate<=0;next_points<=0;next_notes<=0;next_vel<=velocity;next_target<=target;
                    idx<=0;count<=0;peak<=0;state<=PREP;
                end
                PREP: begin
                    level[idx]<=good_q[idx] && meta[20] ? data_q[idx*8 +: 8] : 8'd0;
                    if(idx==107) begin idx<=0;state<=SEARCH; end else idx<=idx+1'b1;
                end
                SEARCH: begin
                    if(level[idx]>peak) begin peak<=level[idx];px<=ex;py<=ey;seed<=idx;end
                    if(idx==107) state<=PICK;else idx<=idx+1'b1;
                end
                PICK: begin
                    if(peak<OFF_TH) state<=MATCH_INIT;
                    else begin
                        sx<=peak*px;sy<=peak*py;sw<=peak;
                        queue[0]<=seed;head<=0;tail<=1;level[seed]<=0;chosen[seed]<=1;
                        state<=POP;
                    end
                end
                POP: begin
                    // Flood the whole connected region, not just the strongest cell's radius.
                    hx<=qmeta[19:10];hy<=qmeta[9:0];head<=head+1'b1;
                    idx<=0;state<=SUM;
                end
                SUM: begin
                    if(sep<=RADIUS && w!=0) begin
                        sx<=sx+wx;sy<=sy+wy;sw<=sw+w;level[idx]<=0;chosen[idx]<=1;
                        queue[tail]<=idx;tail<=tail+1'b1;
                    end
                    if(idx==107) state<=BFS_NEXT;else idx<=idx+1'b1;
                end
                BFS_NEXT: begin
                    if(head<tail) state<=POP;else state<=DIV_INIT;
                end
                DIV_INIT: begin
                    if(sw==0) state<=PUBLISH;
                    else begin qx<=sx;qy<=sy;rx<=0;ry<=0;bitno<=25;state<=DIVIDE; end
                end
                DIVIDE: begin
                    rx<=nx>=sw ? nx-sw : nx; qx<={qx[24:0],nx>=sw};
                    ry<=ny>=sw ? ny-sw : ny; qy<={qy[24:0],ny>=sw};
                    if(bitno==0) state<=COMP_STORE;
                    else bitno<=bitno-1'b1;
                end
                COMP_STORE: begin
                    ux[count]<=qx[9:0];uy[count]<=qy[9:0];
                    strength[count]<=peak;weight[count]<=sw;count<=count+1'b1;
                    if(count==3) state<=MATCH_INIT;
                    else begin
                        idx<=0;peak<=0;state<=SEARCH;
                    end
                end
                MATCH_INIT: begin
                    // Bind closest pairs globally before allocating any new track.
                    used<=0;bound<=0;cont<=0;
                    for(i=0;i<4;i=i+1) link[i]<=4;
                    state<=MATCH_RESET;
                end
                MATCH_RESET: begin
                    ci<=0;mi<=0;nearest<=TRACK_R+1;match_id<=4;best_c<=4;
                    state<=MATCH;
                end
                MATCH: begin
                    if(ci<count && !bound[ci] && gate[mi] && !used[mi] &&
                       distance(ux[ci],uy[ci],tx[mi],ty[mi])<nearest) begin
                        nearest<=distance(ux[ci],uy[ci],tx[mi],ty[mi]);
                        match_id<=mi;best_c<=ci;
                    end
                    if(mi==3) begin
                        mi<=0;
                        if(ci==3) state<=MATCH_PICK;else ci<=ci+1'b1;
                    end else mi<=mi+1'b1;
                end
                MATCH_PICK: begin
                    if(match_id<4) begin
                        link[best_c]<=match_id;bound[best_c]<=1;cont[best_c]<=1;
                        used[match_id]<=1;state<=MATCH_RESET;
                    end else begin ci<=0;state<=ALLOC;end
                end
                ALLOC: begin
                    if(ci<count && !bound[ci] && strength[ci]>=ON_TH && (used|gate[3:0])!=4'b1111) begin
                        if(!used[0] && !gate[0]) begin link[ci]<=0;used[0]<=1;end
                        else if(!used[1] && !gate[1]) begin link[ci]<=1;used[1]<=1;end
                        else if(!used[2] && !gate[2]) begin link[ci]<=2;used[2]<=1;end
                        else begin link[ci]<=3;used[3]<=1;end
                        bound[ci]<=1;
                    end
                    if(ci==3) begin ci<=0;state<=LOAD;end
                    else ci<=ci+1'b1;
                end
                LOAD: begin
                    if(ci>=count) state<=PUBLISH;
                    else if(link[ci]<4) begin
                        slot<=link[ci];cx<=ux[ci];cy<=uy[ci];
                        peak<=strength[ci];sw<=weight[ci];
                        match_id<=cont[ci] ? link[ci] : 3'd4;state<=FILTER;
                    end else begin
                        ci<=ci+1'b1;
                    end
                end
                FILTER: begin
                    raw_x<=cx;raw_y<=cy;
                    dfx<=$signed({1'b0,cx,4'b0000})-$signed({1'b0,fx[slot]});
                    dfy<=$signed({1'b0,cy,4'b0000})-$signed({1'b0,fy[slot]});
                    state<=ABS;
                end
                ABS: begin
                    magx<=dfx<0 ? -dfx : dfx;magy<=dfy<0 ? -dfy : dfy;
                    state<=STEP;
                end
                STEP: begin
                    stepx<=dfx<0 ? -stepx_n : stepx_n;
                    stepy<=dfy<0 ? -stepy_n : stepy_n;
                    state<=APPLY;
                end
                APPLY: begin
                    if(!held || XY_SHIFT==0) begin
                        fx[slot]<={raw_x,4'b0000};fy[slot]<={raw_y,4'b0000};
                    end else begin
                        if(magx>XY_DEAD*16) fx[slot]<=$signed({1'b0,fx[slot]})+stepx;
                        if(magy>XY_DEAD*16) fy[slot]<=$signed({1'b0,fy[slot]})+stepy;
                    end
                    state<=LOCK;
                end
                LOCK: begin
                    if(!held || XY_SHIFT==0 || XY_LOCK==0) begin
                        cx<=out_x;cy<=out_y;lx[slot]<=out_x;ly[slot]<=out_y;
                        mx[slot]<=out_x;my[slot]<=out_y;
                        moving[slot]<=0;run[slot]<=0;still[slot]<=0;lim[slot]<=lock_size;
                    end else if(!moving[slot]) begin
                        cx<=lx[slot];cy<=ly[slot];still[slot]<=0;lim[slot]<=lock_now;
                        if(far_move) begin
                            if(run[slot]>=XY_CONFIRM-1) begin
                                cx<=out_x;cy<=out_y;lx[slot]<=out_x;ly[slot]<=out_y;
                                mx[slot]<=out_x;my[slot]<=out_y;
                                moving[slot]<=1;run[slot]<=0;lim[slot]<=lock_size;
                            end else run[slot]<=run[slot]+1'b1;
                        end else run[slot]<=0;
                    end else begin
                        cx<=out_x;cy<=out_y;lx[slot]<=out_x;ly[slot]<=out_y;lim[slot]<=lock_size;
                        if(quiet) begin
                            if(still[slot]>=XY_STILL-1) begin moving[slot]<=0;still[slot]<=0;end
                            else still[slot]<=still[slot]+1'b1;
                        end else begin mx[slot]<=out_x;my[slot]<=out_y;still[slot]<=0;end
                    end
                    state<=ZONE;
                end
                ZONE: begin
                    new_col<=match_id<4 && keep_x ? col[slot] : x7[12:10];
                    new_row<=match_id<4 && keep_y ? row[slot] : cy<192 ? 0 : cy<384 ? 1 : 2;
                    state<=STORE;
                end
                STORE: begin
                    next_gate[slot]<=1;
                    next_points[slot*21 +: 21]<={1'b1,cx,cy};
                    next_target[slot*32 +: 32]<=scale[degree];
                    next_notes[key_index(degree)]<=1;
                    if(!held) next_vel[slot*8 +: 8]<=gain(peak);
                    tx[slot]<=raw_x;ty[slot]<=raw_y;col[slot]<=new_col;row[slot]<=new_row;
                    ci<=ci+1'b1;state<=LOAD;
                end
                PUBLISH: begin
                    gate<={17'd0,next_gate};velocity<=next_vel;points<=next_points;
                    target<=next_target;note_mask<=next_notes;selected<=chosen;update<=1;state<=IDLE;
                end
                default:state<=IDLE;
            endcase
        end
    end
endmodule


