// Physical touch-support detector. Normalized 8-bit input; no note layout.
// Produces up to ten GLOBAL electrode masks, allowing shared electrodes.
// Dense exact search is local to <=12 active electrodes per overlap component.
module touch_patch_detector #(parameter SNAPSHOT=1,OUTPUT_SNAPSHOT=1,PRENORMALIZED=0,
    ACTIVE_LEVEL=7,STRONG_LEVEL=12,BRIDGE_LEVEL=4,PATCH_COST=128)(
    input clk,input rst,input start,
    input [863:0] delta,input [107:0] healthy,
    output reg busy,output reg done,output reg [1:0] error,
    output reg [3:0] count,output [1079:0] patches,
    output reg [19:0] cycles
);
    `include "src/touch/touch_patch_tables.vh"
    localparam IDLE=0,PREP=1,SCAN=2,COMP_INIT=3,EXPAND=4,MAP_INIT=5,
        MAP=6,OPT_INIT=7,OPT_FETCH=8,OPT_BUILD=9,CORE_START=10,CORE_WAIT=11,
        COPY_INIT=12,COPY=13,COPY_STORE=14,NEXT_COMP=15,FINISH=16,
        GROUP_LOAD=17,GROUP_READ=18,GROUP_ACC=19,GROUP_CHECK=20,
        SCAN_APPLY=21,EXPAND_APPLY=22,OPT_APPLY=23;
    reg [4:0] state,return_state;
    reg [863:0] input_snapshot;
    reg [107:0] healthy_snapshot,coverage,remaining,component,global_mask;
    wire [863:0] input_q=SNAPSHOT ? input_snapshot : delta;
    wire [107:0] healthy_q=(SNAPSHOT ? healthy_snapshot : healthy)&PATCH_VALID;
    reg [208:0] eligible;
    reg [7:0] level_snapshot[0:107];
    wire [7:0] level[0:107];
    reg [6:0] idx,global_index[0:11];
    reg [3:0] local_index[0:107],n,li,copy_id,work_count;
    reg [2:0] oi;
    reg [7:0] gid;
    reg changed;
    reg [1079:0] work_patches;
    reg [1079:0] patches_snapshot;
    // In the frontend, the detector is idle for the whole tracker job. The
    // reconstruction bank itself remains the published result until restart.
    assign patches=OUTPUT_SNAPSHOT ? patches_snapshot : error==0 ? work_patches : 1080'd0;
    reg [191:0] energy;
    reg [7:0] square_level_q;
    reg [3:0] square_index_q;
    reg square_valid_q;
    wire [15:0] square_value=square_level_q*square_level_q;
    reg [719:0] masks;
    reg [59:0] valid;
    reg core_start;
    wire core_done,core_overflow;
    wire [3:0] core_count;
    wire [119:0] core_patches;
    wire [11:0] core_patch[0:9];
    wire [7:0] input_cell[0:107];
    genvar g;
    generate for(g=0;g<10;g=g+1)begin: core_records
        assign core_patch[g]=core_patches[g*12 +: 12];
    end
    for(g=0;g<108;g=g+1)begin: input_records
        assign input_cell[g]=input_q[g*8 +: 8];
        // PRENORMALIZED requires zero levels for every unhealthy/unpopulated
        // channel, and an immutable source bank through detector.done.
        assign level[g]=PRENORMALIZED ? input_cell[g] : level_snapshot[g];
    end endgenerate
    // energy/options are held through CORE_WAIT and reconstruction.
    touch_patch_cover #(.PATCH_COST(PATCH_COST),.SNAPSHOT(0)) core(.clk(clk),.rst(rst || state==IDLE),.start(core_start),.cell_count(n),
        .energy(energy),.option_masks(masks),.option_valid(valid),
        .busy(),.done(core_done),.overflow(core_overflow),.count(core_count),
        .patches(core_patches),.cost(),.cycles());
    reg [31:0] descriptor;
    reg [5:0] edges;
    reg [2:0] member;
    wire [39:0] choices=cell_options(global_index[li]);
    wire [7:0] option_gid=choices[oi*8 +: 8];
    wire [5:0] option_index=li*6'd5+oi;
    reg [107:0] group_mask;
    reg [11:0] local_mask;
    reg group_strong;
    reg [3:0] active_cells,present_cells;
    wire [6:0] ch=descriptor[member*7 +: 7];
    reg [6:0] member_ch;
    reg [7:0] member_level;
    reg [3:0] member_local;
    reg member_component,member_valid;
    // Opposite corner cells alone do not form one edge-connected fingertip.
    // A weak real side response >=4 may bridge active cells >=7.
    function edge_connected;
        input [3:0] active_bits,present_bits;input [5:0] edges;
        reg [3:0] reached,expanded;integer step,a,b,edge_id;
        begin
            reached=active_bits&(~active_bits+4'd1);
            for(step=0;step<3;step=step+1)begin
                expanded=reached;edge_id=0;
                for(a=0;a<4;a=a+1)for(b=a+1;b<4;b=b+1)begin
                    if(edges[edge_id] && present_bits[a] && present_bits[b] && (reached[a] || reached[b]))begin
                        expanded[a]=1;expanded[b]=1;
                    end
                    edge_id=edge_id+1;
                end
                reached=expanded;
            end
            edge_connected=(reached&active_bits)==active_bits;
        end
    endfunction
    function [107:0] first_mask;
        input [107:0] bits;
        begin first_mask=bits&(~bits+108'd1);end
    endfunction
    integer k;
    always @(posedge clk)begin
        if(rst)begin
            busy<=0;done<=0;error<=0;count<=0;patches_snapshot<=0;cycles<=0;state<=IDLE;
            input_snapshot<=0;healthy_snapshot<=0;coverage<=0;remaining<=0;component<=0;
            eligible<=0;idx<=0;n<=0;li<=0;oi<=0;gid<=0;changed<=0;
            return_state<=0;descriptor<=0;edges<=0;member<=0;member_ch<=0;
            member_level<=0;member_local<=0;member_component<=0;member_valid<=0;
            group_mask<=0;local_mask<=0;group_strong<=0;active_cells<=0;present_cells<=0;
            energy<=0;masks<=0;valid<=0;core_start<=0;square_level_q<=0;square_index_q<=0;square_valid_q<=0;
            copy_id<=0;work_count<=0;work_patches<=0;global_mask<=0;
            for(k=0;k<108;k=k+1)begin level_snapshot[k]<=0;local_index[k]<=15;end
            for(k=0;k<12;k=k+1)global_index[k]<=0;
        end else begin
            done<=0;core_start<=0;
            square_valid_q<=0;
            // Commit in the following existing MAP/OPT_INIT slot. No new state.
            if(square_valid_q)for(k=0;k<12;k=k+1)if(square_index_q==k)energy[k*16+:16]<=square_value;
            if(busy)cycles<=cycles+1'b1;
            // Bound malformed/broad input work instead of stalling acquisition.
            if(busy && cycles==20'd249999)begin error<=3;state<=FINISH;end
            else case(state)
                IDLE:if(start)begin
                    if(SNAPSHOT)begin input_snapshot<=delta;healthy_snapshot<=healthy;end
                    busy<=1;error<=0;cycles<=0;idx<=0;coverage<=0;eligible<=0;
                    work_count<=0;work_patches<=0;state<=PREP;
                end
                PREP:begin
                    if(!PRENORMALIZED)level_snapshot[idx]<=healthy_q[idx] ? input_cell[idx] : 8'd0;
                    if(idx==107)begin gid<=0;state<=SCAN;end else idx<=idx+1'b1;
                end
                // One indexed electrode read is shared by all four members.
                // The old four-way combinational network exhausted routing.
                GROUP_LOAD:begin
                    descriptor<=patch_desc(gid);edges<=patch_edges(gid);member<=0;
                    group_mask<=0;local_mask<=0;group_strong<=0;active_cells<=0;present_cells<=0;
                    state<=GROUP_READ;
                end
                GROUP_READ:begin
                    member_ch<=ch;member_level<=ch<108 ? level[ch] : 8'd0;
                    member_local<=ch<108 ? local_index[ch] : 4'd15;
                    member_component<=ch<108 && component[ch];
                    member_valid<=member<descriptor[31:28] && ch<108;
                    state<=GROUP_ACC;
                end
                GROUP_ACC:begin
                    if(member_valid)begin
                        if(member_level>=ACTIVE_LEVEL)begin
                            active_cells[member]<=1;group_mask[member_ch]<=1;
                            if(member_component && member_local<12)local_mask[member_local]<=1;
                        end
                        if(member_level>=STRONG_LEVEL)group_strong<=1;
                        if(member_level>=BRIDGE_LEVEL)present_cells[member]<=1;
                    end
                    if(member==3 || member+1'b1>=descriptor[31:28])state<=GROUP_CHECK;
                    else begin member<=member+1'b1;state<=GROUP_READ;end
                end
                GROUP_CHECK:begin
                    if(!edge_connected(active_cells,present_cells,edges))group_strong<=0;
                    state<=return_state;
                end
                SCAN:begin return_state<=SCAN_APPLY;state<=GROUP_LOAD;end
                SCAN_APPLY:begin
                    eligible[gid]<=group_strong;
                    if(group_strong)coverage<=coverage|group_mask;
                    if(gid==208)state<=COMP_INIT;else begin gid<=gid+1'b1;state<=SCAN;end
                end
                COMP_INIT:begin
                    remaining<=coverage;component<=first_mask(coverage);gid<=0;changed<=0;
                    if(coverage==0)state<=FINISH;else state<=EXPAND;
                end
                EXPAND:begin
                    return_state<=EXPAND_APPLY;
                    state<=eligible[gid] ? GROUP_LOAD : EXPAND_APPLY;
                end
                EXPAND_APPLY:begin
                    if(eligible[gid] && |(group_mask&component))begin
                        if(|(group_mask&~component))changed<=1;
                        component<=component|group_mask;
                    end
                    if(gid==208)begin
                        gid<=0;
                        if(changed || (eligible[gid] && |(group_mask&component) && |(group_mask&~component)))begin changed<=0;state<=EXPAND;end
                        else state<=MAP_INIT;
                    end else begin gid<=gid+1'b1;state<=EXPAND;end
                end
                MAP_INIT:begin idx<=0;n<=0;energy<=0;square_valid_q<=0;state<=MAP;end
                MAP:begin
                    if(component[idx])begin
                        if(n==12)begin error<=1;state<=FINISH;end
                        else begin
                            global_index[n]<=idx;local_index[idx]<=n;
                            square_level_q<=level[idx];square_index_q<=n;square_valid_q<=1;
                            n<=n+1'b1;
                        end
                    end
                    if(!(component[idx] && n==12))begin
                        if(idx==107)state<=OPT_INIT;else idx<=idx+1'b1;
                    end
                end
                OPT_INIT:begin li<=0;oi<=0;masks<=0;valid<=0;state<=OPT_FETCH;end
                OPT_FETCH:begin gid<=option_gid;state<=OPT_BUILD;end
                OPT_BUILD:begin return_state<=OPT_APPLY;state<=GROUP_LOAD;end
                OPT_APPLY:begin
                    for(k=0;k<60;k=k+1)if(option_index==k)begin
                        masks[k*12 +: 12]<=local_mask;
                        valid[k]<=gid<209 && group_strong && local_mask[li];
                    end
                    if(oi==4)begin
                        oi<=0;
                        if(li+1==n)state<=CORE_START;else begin li<=li+1'b1;state<=OPT_FETCH;end
                    end else begin oi<=oi+1'b1;state<=OPT_FETCH;end
                end
                CORE_START:begin core_start<=1;state<=CORE_WAIT;end
                CORE_WAIT:if(core_done)begin
                    if(core_overflow || work_count+{1'b0,core_count}>10)begin error<=2;state<=FINISH;end
                    else begin copy_id<=0;state<=COPY_INIT;end
                end
                COPY_INIT:begin
                    if(copy_id==core_count)state<=NEXT_COMP;
                    else begin li<=0;global_mask<=0;state<=COPY;end
                end
                COPY:begin
                    if(core_patch[copy_id][li])global_mask[global_index[li]]<=1;
                    if(li+1==n)state<=COPY_STORE;else li<=li+1'b1;
                end
                COPY_STORE:begin
                    for(k=0;k<10;k=k+1)if(work_count==k)work_patches[k*108 +: 108]<=global_mask;
                    work_count<=work_count+1'b1;copy_id<=copy_id+1'b1;state<=COPY_INIT;
                end
                NEXT_COMP:begin
                    remaining<=remaining&~component;
                    component<=first_mask(remaining&~component);
                    if((remaining&~component)==0)state<=FINISH;
                    else begin gid<=0;changed<=0;state<=EXPAND;end
                end
                FINISH:begin
                    count<=error==0 ? work_count : 4'd0;
                    if(OUTPUT_SNAPSHOT)patches_snapshot<=error==0 ? work_patches : 1080'd0;
                    busy<=0;done<=1;state<=IDLE;
                end
                default:begin error<=3;state<=FINISH;end
            endcase
        end
    end
endmodule
