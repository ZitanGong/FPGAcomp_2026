// Bounded, exact local patch cover. This module has no note/keyboard knowledge.
// Upstream supplies at most 12 active electrodes in ONE overlap component and
// up to 5 legal physical patches for each electrode. A patch has <=4 cells.
// Cost = 128 per patch + squared signal for each unexplained electrode.
// DP ties prefer fewer patches, then the first option. No approximate multiply.
module touch_patch_cover #(
    parameter CELLS=12, OPTIONS=5, MAX_TOUCH=10, SNAPSHOT=1, PATCH_COST=128
)(
    input clk,input rst,input start,
    input [3:0] cell_count,
    input [CELLS*16-1:0] energy,
    input [CELLS*OPTIONS*CELLS-1:0] option_masks,
    input [CELLS*OPTIONS-1:0] option_valid,
    output reg busy,output reg done,output reg overflow,
    output reg [3:0] count,
    output reg [MAX_TOUCH*CELLS-1:0] patches,
    output reg [11:0] cost,
    output reg [19:0] cycles
);
    localparam IDLE=0,INIT=1,SETUP=2,FETCH=3,WAIT_RD=4,EVAL=5,
               STORE=6,BACK_SETUP=7,BACK_FETCH=8,BACK_WAIT=9,BACK_EVAL=10,FINISH=11;
    reg [3:0] state;
    reg [CELLS*16-1:0] energy_snapshot;
    reg [CELLS*OPTIONS*CELLS-1:0] masks_snapshot;
    reg [CELLS*OPTIONS-1:0] valid_snapshot;
    wire [CELLS*16-1:0] energy_q=SNAPSHOT ? energy_snapshot : energy;
    wire [CELLS*OPTIONS*CELLS-1:0] masks_q=SNAPSHOT ? masks_snapshot : option_masks;
    wire [CELLS*OPTIONS-1:0] valid_q=SNAPSHOT ? valid_snapshot : option_valid;
    wire [15:0] cell_energy[0:CELLS-1];
    wire [CELLS-1:0] mask_option[0:CELLS*OPTIONS-1];
    genvar g;
    generate for(g=0;g<CELLS;g=g+1)begin: energies
        assign cell_energy[g]=energy_q[g*16 +: 16];
    end
    for(g=0;g<CELLS*OPTIONS;g=g+1)begin: options
        assign mask_option[g]=masks_q[g*CELLS +: CELLS];
    end endgenerate
    reg [CELLS-1:0] cursor,full,remaining;
    reg [3:0] bit_id;
    reg [2:0] option_id,best_option;
    reg [16:0] best_cost;
    reg [3:0] best_count;
    reg [CELLS-1:0] read_addr;
    reg [18:0] read_data;
    reg [OPTIONS*CELLS-1:0] bit_masks_q;
    reg [OPTIONS-1:0] bit_valid_q;
    reg [15:0] bit_energy_q;
    reg [OPTIONS*CELLS-1:0] bit_masks_comb;
    reg [OPTIONS-1:0] bit_valid_comb;
    reg [15:0] bit_energy_comb;
    integer cell_mux,option_mux;
    // Preselect the cell during existing FETCH/wait slots. The DP result
    // then selects only OPTIONS entries, rather than CELLS*OPTIONS entries.
    always @*begin
        bit_masks_comb=0;bit_valid_comb=0;bit_energy_comb=0;
        for(cell_mux=0;cell_mux<CELLS;cell_mux=cell_mux+1)if(bit_id==cell_mux)begin
            bit_masks_comb=masks_q[cell_mux*OPTIONS*CELLS+:OPTIONS*CELLS];
            bit_valid_comb=valid_q[cell_mux*OPTIONS+:OPTIONS];
            bit_energy_comb=energy_q[cell_mux*16+:16];
        end
    end
    // RAM is deliberately not reset. Entry zero is initialized per transaction.
    reg [18:0] dp [0:(1<<CELLS)-1] /* synthesis syn_ramstyle="block_ram" */;
    wire dp_write=!rst && (state==INIT || (state==STORE && best_cost<=4095));
    wire [CELLS-1:0] dp_write_addr=state==INIT ? {CELLS{1'b0}} : cursor;
    wire [18:0] dp_write_data=state==INIT ? 19'd0 : {best_option,best_count,best_cost[11:0]};
    // One unconditional RAM process: no reset, no FSM-dependent write ports.
    always @(posedge clk) begin
        if(dp_write)dp[dp_write_addr]<=dp_write_data;
        read_data<=dp[read_addr];
    end
    function [3:0] first_bit;
        input [CELLS-1:0] bits;
        integer i;reg found;
        begin
            first_bit=0;found=0;
            for(i=0;i<CELLS;i=i+1) if(bits[i] && !found) begin first_bit=i;found=1;end
        end
    endfunction
    wire [CELLS-1:0] single_bit={{(CELLS-1){1'b0}},1'b1}<<bit_id;
    reg [CELLS-1:0] candidate_mask,back_mask;
    reg candidate_valid,back_valid;
    wire [2:0] back_option=read_data[18:16];
    always @*begin
        candidate_mask=0;back_mask=0;candidate_valid=0;back_valid=0;
        for(option_mux=0;option_mux<OPTIONS;option_mux=option_mux+1)begin
            if(option_id==option_mux+1)begin
                candidate_mask=bit_masks_q[option_mux*CELLS+:CELLS];candidate_valid=bit_valid_q[option_mux];
            end
            if(back_option==option_mux+1)begin
                back_mask=bit_masks_q[option_mux*CELLS+:CELLS];back_valid=bit_valid_q[option_mux];
            end
        end
    end
    wire legal=option_id==0 || (candidate_valid && candidate_mask[bit_id]);
    wire [16:0] added=option_id==0 ? {1'b0,bit_energy_q} : PATCH_COST;
    wire [16:0] trial_cost={5'd0,read_data[11:0]}+added;
    wire [3:0] trial_count=read_data[15:12]+(option_id!=0);
    always @(posedge clk) begin
        if(rst) begin
            busy<=0;done<=0;overflow<=0;count<=0;patches<=0;cost<=0;cycles<=0;
            state<=IDLE;energy_snapshot<=0;masks_snapshot<=0;valid_snapshot<=0;
            cursor<=0;full<=0;remaining<=0;bit_id<=0;option_id<=0;
            best_option<=0;best_cost<=0;best_count<=0;read_addr<=0;
            bit_masks_q<=0;bit_valid_q<=0;bit_energy_q<=0;
        end else begin
            done<=0;
            if(busy)cycles<=cycles+1'b1;
            case(state)
                IDLE:if(start)begin
                    busy<=1;overflow<=0;count<=0;patches<=0;cost<=0;cycles<=0;
                    if(SNAPSHOT)begin energy_snapshot<=energy;masks_snapshot<=option_masks;valid_snapshot<=option_valid;end
                    if(cell_count>CELLS)begin overflow<=1;state<=FINISH;end
                    else if(cell_count==0)state<=FINISH;
                    else begin
                        full<={CELLS{1'b1}}>>(CELLS-cell_count);
                        cursor<=1;state<=INIT;
                    end
                end
                INIT:state<=SETUP;
                SETUP:begin
                    bit_id<=first_bit(cursor);option_id<=0;best_option<=0;
                    best_cost<=17'h1ffff;best_count<=15;state<=FETCH;
                end
                FETCH:begin
                    if(option_id==0)begin bit_masks_q<=bit_masks_comb;bit_valid_q<=bit_valid_comb;bit_energy_q<=bit_energy_comb;end
                    read_addr<=cursor&~(option_id==0 ? single_bit : candidate_mask);
                    state<=WAIT_RD;
                end
                WAIT_RD:state<=EVAL;
                EVAL:begin
                    if(legal && (trial_cost<best_cost ||
                       (trial_cost==best_cost && trial_count<best_count)))begin
                        best_cost<=trial_cost;best_count<=trial_count;best_option<=option_id;
                    end
                    if(option_id==OPTIONS)state<=STORE;
                    else begin option_id<=option_id+1'b1;state<=FETCH;end
                end
                STORE:begin
                    if(best_cost>4095)begin overflow<=1;state<=FINISH;end
                    else begin
                        if(cursor==full)begin
                            cost<=best_cost[11:0];remaining<=full;state<=BACK_SETUP;
                        end else begin cursor<=cursor+1'b1;state<=SETUP;end
                    end
                end
                BACK_SETUP:begin
                    if(remaining==0)state<=FINISH;
                    else begin bit_id<=first_bit(remaining);state<=BACK_FETCH;end
                end
                BACK_FETCH:begin
                    bit_masks_q<=bit_masks_comb;bit_valid_q<=bit_valid_comb;bit_energy_q<=bit_energy_comb;
                    read_addr<=remaining;state<=BACK_WAIT;
                end
                BACK_WAIT:state<=BACK_EVAL;
                BACK_EVAL:begin
                    if(back_option==0)remaining<=remaining&~single_bit;
                    else if(count==MAX_TOUCH || !back_valid || !back_mask[bit_id])begin
                        overflow<=1;state<=FINISH;
                    end else begin
                        patches[count*CELLS +: CELLS]<=back_mask;
                        count<=count+1'b1;remaining<=remaining&~back_mask;
                    end
                    if(back_option==0 || (count<MAX_TOUCH && back_valid && back_mask[bit_id]))state<=BACK_SETUP;
                end
                FINISH:begin
                    // Never publish a truncated answer as a valid finger count.
                    if(overflow)begin count<=0;patches<=0;end
                    busy<=0;done<=1;state<=IDLE;
                end
                default:begin overflow<=1;state<=FINISH;end
            endcase
        end
    end
endmodule
